import json
import logging
import os
import queue
import re
import sqlite3
import threading
import time
import uuid
from contextlib import contextmanager
from pathlib import Path
from typing import Any, Dict, Iterator, List, Optional
from urllib.parse import urlparse, urlunparse

import sqlitecloud
from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")

logger = logging.getLogger("fincacontrol.db")

SQLITECLOUD_URL = os.getenv("SQLITECLOUD_URL", "").strip()
SQLITECLOUD_DB = os.getenv("SQLITECLOUD_DB", "fincacontrol.sqlite").strip()
DB_POOL_SIZE = max(1, min(16, int(os.getenv("DB_POOL_SIZE", "6"))))
DB_CONNECT_TIMEOUT = float(os.getenv("DB_CONNECT_TIMEOUT", "10"))

_DB_NAME_RE = re.compile(r"^[a-zA-Z0-9._-]+$")
_POOL: "queue.LifoQueue[Any]" = queue.LifoQueue(maxsize=DB_POOL_SIZE)
_POOL_LOCK = threading.Lock()
_LOCAL_WRITE_LOCK = threading.RLock()


class DatabaseUnavailableError(RuntimeError):
    """Error controlado cuando SQLite Cloud no está accesible."""


def now_ms() -> int:
    return int(time.time() * 1000)


def get_active_db_name() -> str:
    local_path = os.getenv("SQLITE_LOCAL_PATH", "").strip()
    if local_path:
        return Path(local_path).name
    raw_url = os.getenv("SQLITECLOUD_URL", SQLITECLOUD_URL).strip()
    if raw_url:
        try:
            _, db_name = _normalize_connection_url(raw_url)
            return db_name
        except Exception:
            pass
    return SQLITECLOUD_DB


def is_unique_violation(exc: Exception) -> bool:
    msg = str(exc).lower()
    return "unique constraint" in msg or "constraint failed: unique" in msg or "unique" in msg


def is_constraint_violation(exc: Exception) -> bool:
    msg = str(exc).lower()
    return (
        "constraint" in msg
        or "unique" in msg
        or "foreign key" in msg
        or "check constraint" in msg
        or "syntax" in msg
    )


def _validate_db_name(db_name: str) -> str:
    clean = db_name.strip()
    if not clean or not _DB_NAME_RE.match(clean):
        raise ValueError(
            f"Nombre de base de datos inválido: '{db_name}'. Solo se permiten letras, números, '.', '_' y '-'."
        )
    return clean


def _normalize_connection_url(raw_url: str) -> tuple[str, str]:
    parsed = urlparse(raw_url)
    db_name = parsed.path.lstrip("/") if parsed.path and parsed.path != "/" else SQLITECLOUD_DB
    if db_name == "chinook.sqlite":
        db_name = SQLITECLOUD_DB
    db_name = _validate_db_name(db_name)
    # Conectar al nodo raíz y seleccionar la BD con USE DATABASE (compatibilidad total con driver sqlitecloud)
    node_url = urlunparse((parsed.scheme, parsed.netloc, "", "", parsed.query, ""))
    return node_url, db_name


def _create_raw_connection():
    local_path = os.getenv("SQLITE_LOCAL_PATH", "").strip()
    if local_path:
        conn = sqlite3.connect(
            local_path,
            timeout=DB_CONNECT_TIMEOUT,
            isolation_level=None,  # Autocommit explícito para controlar BEGIN IMMEDIATE / COMMIT / ROLLBACK
            check_same_thread=False,
        )
        conn.execute("PRAGMA foreign_keys = ON;")
        conn.execute("PRAGMA journal_mode = WAL;")
        return conn

    raw_url = os.getenv("SQLITECLOUD_URL", SQLITECLOUD_URL).strip()
    if not raw_url:
        raise DatabaseUnavailableError("Falta SQLITECLOUD_URL en las variables de entorno.")

    node_url, db_name = _normalize_connection_url(raw_url)
    last_err = None
    for attempt in range(3):
        try:
            conn = sqlitecloud.connect(node_url)
            conn.execute(f"USE DATABASE {db_name};")
            conn.execute("PRAGMA foreign_keys = ON;")
            return conn
        except Exception as exc:
            last_err = exc
            logger.warning("Reintentando conexión a SQLite Cloud (%d/3): %s", attempt + 1, exc)
            time.sleep(0.5 * (attempt + 1))
    raise DatabaseUnavailableError(f"No se pudo conectar a SQLite Cloud ({db_name}): {last_err}") from last_err


def _safe_close_raw(raw_conn) -> None:
    if raw_conn is None:
        return
    try:
        raw_conn.close()
    except Exception as exc:
        logger.debug("Error cerrando conexión física: %s", exc)


def _acquire_raw_conn():
    try:
        return _POOL.get_nowait()
    except queue.Empty:
        return _create_raw_connection()


def _release_raw_conn(raw_conn, *, discard: bool = False) -> None:
    if raw_conn is None:
        return
    if discard:
        _safe_close_raw(raw_conn)
        return
    try:
        _POOL.put_nowait(raw_conn)
    except queue.Full:
        _safe_close_raw(raw_conn)


def init_pool(prewarm: int = 1) -> None:
    """Precalienta conexiones iniciales al arrancar FastAPI (lifespan)."""
    if os.getenv("SQLITE_LOCAL_PATH", "").strip():
        return
    raw_url = os.getenv("SQLITECLOUD_URL", SQLITECLOUD_URL).strip()
    if not raw_url:
        logger.warning("SQLITECLOUD_URL no configurada; se omite precalentamiento del pool.")
        return
    for _ in range(min(prewarm, DB_POOL_SIZE)):
        try:
            conn = _create_raw_connection()
            _release_raw_conn(conn)
        except Exception as exc:
            logger.warning("Precalentamiento del pool omitido por error de red: %s", exc)
            break


def close_pool() -> None:
    """Cierra ordenadamente todas las conexiones en el pool al apagar FastAPI."""
    with _POOL_LOCK:
        while True:
            try:
                raw = _POOL.get_nowait()
                _safe_close_raw(raw)
            except queue.Empty:
                break


def _rows_to_dicts(cursor) -> List[Dict[str, Any]]:
    if not cursor or not cursor.description:
        return []
    cols = [col[0] for col in cursor.description]
    rows = cursor.fetchall()
    return [dict(zip(cols, row)) for row in rows]


def _one_row_to_dict(cursor) -> Optional[Dict[str, Any]]:
    if not cursor or not cursor.description:
        return None
    cols = [col[0] for col in cursor.description]
    row = cursor.fetchone()
    return dict(zip(cols, row)) if row is not None else None


class ManagedCloudConnection:
    """Conexión obtenida del pool con soporte para context manager y transacciones atómicas."""

    def __init__(self, in_transaction: bool = False):
        self._in_transaction = in_transaction
        self._closed = False
        self._discard = False
        self._local_lock_held = False
        if in_transaction and os.getenv("SQLITE_LOCAL_PATH", "").strip():
            _LOCAL_WRITE_LOCK.acquire()
            self._local_lock_held = True
        self._raw = _acquire_raw_conn()

    def __enter__(self) -> "ManagedCloudConnection":
        return self

    def __exit__(self, exc_type, exc_val, exc_tb) -> None:
        if exc_type is not None and not is_constraint_violation(exc_val):
            self._discard = True
        self.close()

    def _is_read_only_sql(self, sql: str) -> bool:
        stripped = sql.lstrip().upper()
        return stripped.startswith("SELECT") or stripped.startswith("WITH") or stripped.startswith("PRAGMA")

    def execute(self, sql: str, params: tuple = ()):
        # REGLA ESTRICTA (MEJ-04 / MEJ-06):
        # - Dentro de una transacción abierta NUNCA reintentar ni cambiar de conexión.
        # - En escrituras fuera de transacción tampoco reintentar automáticamente para evitar duplicados.
        if self._in_transaction or not self._is_read_only_sql(sql):
            try:
                return self._raw.execute(sql, params) if params else self._raw.execute(sql)
            except Exception as exc:
                if not is_constraint_violation(exc):
                    self._discard = True
                raise

        # Solo lecturas idempotentes (SELECT) permiten 1 reintento con conexión fresca
        for retry in range(2):
            try:
                return self._raw.execute(sql, params) if params else self._raw.execute(sql)
            except Exception as exc:
                if is_constraint_violation(exc) or retry == 1:
                    if not is_constraint_violation(exc):
                        self._discard = True
                    raise
                logger.warning("Reintentando lectura SELECT con conexión nueva del pool: %s", exc)
                _safe_close_raw(self._raw)
                self._raw = _create_raw_connection()

    def fetch_all(self, sql: str, params: tuple = ()) -> List[Dict[str, Any]]:
        cur = self.execute(sql, params)
        return _rows_to_dicts(cur)

    def fetch_one(self, sql: str, params: tuple = ()) -> Optional[Dict[str, Any]]:
        cur = self.execute(sql, params)
        return _one_row_to_dict(cur)

    def close(self):
        if self._closed:
            return
        self._closed = True
        try:
            _release_raw_conn(self._raw, discard=self._discard)
            self._raw = None
        finally:
            if self._local_lock_held:
                self._local_lock_held = False
                try:
                    _LOCAL_WRITE_LOCK.release()
                except RuntimeError:
                    pass


def get_connection() -> ManagedCloudConnection:
    return ManagedCloudConnection(in_transaction=False)


@contextmanager
def transaction() -> Iterator[ManagedCloudConnection]:
    """
    Ejecuta un bloque atómico BEGIN IMMEDIATE / COMMIT / ROLLBACK sobre una conexión del pool.
    """
    conn = ManagedCloudConnection(in_transaction=True)
    begun = False
    try:
        conn.execute("BEGIN IMMEDIATE;")
        begun = True
        yield conn
        conn.execute("COMMIT;")
    except Exception:
        if begun:
            try:
                conn.execute("ROLLBACK;")
            except Exception as rb_err:
                logger.error("Fallo durante ROLLBACK; descartando conexión del pool: %s", rb_err)
                conn._discard = True
        raise
    finally:
        conn.close()


def fetch_all(sql: str, params: tuple = ()) -> List[Dict[str, Any]]:
    with get_connection() as conn:
        return conn.fetch_all(sql, params)


def fetch_one(sql: str, params: tuple = ()) -> Optional[Dict[str, Any]]:
    with get_connection() as conn:
        return conn.fetch_one(sql, params)


def execute_write(sql: str, params: tuple = ()) -> None:
    with get_connection() as conn:
        conn.execute(sql, params)


def registrar_auditoria(
    conn,
    *,
    id_usuario: str,
    rol_momento: str,
    modulo: str,
    tipo_accion: str,
    entidad_afectada: str,
    id_entidad_afectada: str,
    datos: Dict[str, Any],
    id_finca: str = "finca-01",
    origen_conectividad: str = "ONLINE_DIRECTO",
    fecha_hora_campo: Optional[int] = None,
) -> str:
    """Inserta un registro inmutable (append-only) en HISTORIAL_ACCIONES aislado por id_finca."""
    id_historial = f"aud-{uuid.uuid4()}"
    ts_srv = now_ms()
    conn.execute(
        """
        INSERT INTO HISTORIAL_ACCIONES (
            id_historial, id_finca, id_usuario, rol_momento, modulo, tipo_accion,
            entidad_afectada, id_entidad_afectada, datos_json,
            origen_conectividad, fecha_hora_campo, fecha_hora_servidor
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """,
        (
            id_historial,
            id_finca,
            id_usuario,
            rol_momento,
            modulo,
            tipo_accion,
            entidad_afectada,
            id_entidad_afectada,
            json.dumps(datos, ensure_ascii=False),
            origen_conectividad,
            fecha_hora_campo or ts_srv,
            ts_srv,
        ),
    )
    return id_historial


def ensure_multifinca_schema() -> None:
    """
    Migra de forma idempotente cualquier instancia previa (monofinca id_config = 1)
    hacia el esquema Multi-Finca (id_finca) sin perder ningún dato existente en SQLite Cloud.
    """
    try:
        with get_connection() as conn:
            tablas = conn.fetch_all(
                "SELECT name FROM sqlite_master WHERE type='table' AND name='CONFIGURACION_FINCA'"
            )
            if not tablas:
                return

            cols_cfg = {r["name"] for r in conn.fetch_all("PRAGMA table_info(CONFIGURACION_FINCA);")}
            if "id_finca" not in cols_cfg:
                logger.info("Migrando CONFIGURACION_FINCA a esquema Multi-Finca (id_finca)...")
                conn.execute(
                    """
                    CREATE TABLE IF NOT EXISTS CONFIGURACION_FINCA_V2 (
                        id_finca TEXT PRIMARY KEY,
                        nombre_finca TEXT NOT NULL,
                        hierro_oficial TEXT NOT NULL,
                        proposito_principal TEXT NOT NULL,
                        ubicacion TEXT,
                        capacidad_tanque_litros REAL NOT NULL DEFAULT 2000.0,
                        precio_ref_leche REAL NOT NULL DEFAULT 0.45,
                        precio_ref_carne_kg REAL NOT NULL DEFAULT 1.85,
                        dias_gestacion_ref INTEGER NOT NULL DEFAULT 283,
                        dias_alerta_secado INTEGER NOT NULL DEFAULT 60,
                        actualizado_en INTEGER NOT NULL
                    );
                    """
                )
                conn.execute(
                    """
                    INSERT OR IGNORE INTO CONFIGURACION_FINCA_V2 (
                        id_finca, nombre_finca, hierro_oficial, proposito_principal,
                        ubicacion, capacidad_tanque_litros, precio_ref_leche,
                        precio_ref_carne_kg, dias_gestacion_ref, dias_alerta_secado, actualizado_en
                    )
                    SELECT 'finca-01', nombre_finca, hierro_oficial, proposito_principal,
                           ubicacion, capacidad_tanque_litros, precio_ref_leche,
                           precio_ref_carne_kg, dias_gestacion_ref, dias_alerta_secado, actualizado_en
                    FROM CONFIGURACION_FINCA;
                    """
                )
                conn.execute("DROP TABLE CONFIGURACION_FINCA;")
                conn.execute("ALTER TABLE CONFIGURACION_FINCA_V2 RENAME TO CONFIGURACION_FINCA;")

            tablas_con_finca = [
                ("USUARIOS", "TEXT NOT NULL DEFAULT 'finca-01'"),
                ("CATALOGO_RAZAS", "TEXT"),
                ("ANIMALES", "TEXT NOT NULL DEFAULT 'finca-01'"),
                ("TANQUE_LECHE", "TEXT NOT NULL DEFAULT 'finca-01'"),
                ("TRANSACCIONES_FINANCIERAS", "TEXT NOT NULL DEFAULT 'finca-01'"),
                ("REGISTROS_ORDENO", "TEXT NOT NULL DEFAULT 'finca-01'"),
                ("VENTAS_LECHE", "TEXT NOT NULL DEFAULT 'finca-01'"),
                ("REGISTROS_PESAJE", "TEXT NOT NULL DEFAULT 'finca-01'"),
                ("VENTAS_CANAL", "TEXT NOT NULL DEFAULT 'finca-01'"),
                ("EVENTOS_SANITARIOS", "TEXT NOT NULL DEFAULT 'finca-01'"),
                ("EVENTOS_REPRODUCTIVOS", "TEXT NOT NULL DEFAULT 'finca-01'"),
                ("HISTORIAL_ACCIONES", "TEXT NOT NULL DEFAULT 'finca-01'"),
            ]
            for tbl, col_def in tablas_con_finca:
                cols = {r["name"] for r in conn.fetch_all(f"PRAGMA table_info({tbl});")}
                if cols and "id_finca" not in cols:
                    logger.info("Agregando columna id_finca a %s...", tbl)
                    conn.execute(f"ALTER TABLE {tbl} ADD COLUMN id_finca {col_def};")

            # Garantizar índice único global insensible a mayúsculas en USUARIOS
            conn.execute(
                "CREATE UNIQUE INDEX IF NOT EXISTS uq_usuarios_login_ci ON USUARIOS(LOWER(identificador_acceso));"
            )

            # Garantizar que el índice de arete activo sea por finca (id_finca, numero_identificador)
            idx_sql_row = conn.fetch_one(
                "SELECT sql FROM sqlite_master WHERE type='index' AND name='uq_numero_id_activo'"
            )
            if idx_sql_row and "id_finca" not in (idx_sql_row.get("sql") or ""):
                conn.execute("DROP INDEX IF EXISTS uq_numero_id_activo;")
            conn.execute(
                "CREATE UNIQUE INDEX IF NOT EXISTS uq_numero_id_activo ON ANIMALES(id_finca, numero_identificador) WHERE estado_actual = 'Activo';"
            )

            # Tablas 15 y 16 (Rev 4.0): LOTES y TOROS_INSEMINACION aisladas por id_finca
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS LOTES (
                    id_lote TEXT PRIMARY KEY,
                    id_finca TEXT NOT NULL DEFAULT 'finca-01',
                    nombre_lote TEXT NOT NULL,
                    tipo_lote TEXT NOT NULL DEFAULT 'General',
                    descripcion TEXT,
                    activo INTEGER NOT NULL DEFAULT 1 CHECK (activo IN (0, 1)),
                    creado_en INTEGER NOT NULL
                );
                """
            )
            conn.execute(
                "CREATE INDEX IF NOT EXISTS idx_lotes_finca ON LOTES(id_finca, activo);"
            )
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS TOROS_INSEMINACION (
                    id_toro_ia TEXT PRIMARY KEY,
                    id_finca TEXT NOT NULL DEFAULT 'finca-01',
                    codigo_pajuela TEXT NOT NULL,
                    nombre_toro TEXT NOT NULL,
                    raza TEXT NOT NULL,
                    procedencia TEXT,
                    dosis_disponibles INTEGER,
                    activo INTEGER NOT NULL DEFAULT 1 CHECK (activo IN (0, 1)),
                    creado_en INTEGER NOT NULL
                );
                """
            )
            conn.execute(
                "CREATE UNIQUE INDEX IF NOT EXISTS uq_toro_ia_finca_codigo ON TOROS_INSEMINACION(id_finca, LOWER(codigo_pajuela));"
            )

            # Columnas Rev 4.0 en ANIMALES y EVENTOS_REPRODUCTIVOS (idempotente)
            cols_ani = {r["name"] for r in conn.fetch_all("PRAGMA table_info(ANIMALES);")}
            for col_name, col_type in [
                ("fecha_nacimiento", "TEXT"),
                ("id_lote", "TEXT"),
                ("fecha_ultimo_servicio", "TEXT"),
                ("tipo_servicio_actual", "TEXT"),
                ("id_padrote_actual", "TEXT"),
                ("id_toro_inseminacion_actual", "TEXT"),
                ("fecha_ultimo_parto", "TEXT"),
                ("fecha_baja", "TEXT"),
                ("causa_baja", "TEXT"),
                ("observaciones_baja", "TEXT"),
            ]:
                if cols_ani and col_name not in cols_ani:
                    conn.execute(f"ALTER TABLE ANIMALES ADD COLUMN {col_name} {col_type};")

            cols_rep = {r["name"] for r in conn.fetch_all("PRAGMA table_info(EVENTOS_REPRODUCTIVOS);")}
            for col_name, col_type in [
                ("tipo_servicio", "TEXT"),
                ("id_toro_inseminacion", "TEXT"),
            ]:
                if cols_rep and col_name not in cols_rep:
                    conn.execute(f"ALTER TABLE EVENTOS_REPRODUCTIVOS ADD COLUMN {col_name} {col_type};")

            # Migración de etiquetas fisiológicas normalizadas sin perder registros
            if cols_ani:
                conn.execute(
                    "UPDATE ANIMALES SET condicion_fisiologica = 'Vaca escotera' WHERE condicion_fisiologica = 'Vaca seca';"
                )
                conn.execute(
                    "UPDATE ANIMALES SET condicion_fisiologica = 'Novilla' WHERE condicion_fisiologica = 'Novilla de vientre';"
                )

            # Sembrar catálogo base de razas si estuviera vacío
            cnt_razas = conn.fetch_one("SELECT COUNT(*) AS total FROM CATALOGO_RAZAS")
            if cnt_razas and int(cnt_razas["total"]) == 0:
                ts = now_ms()
                for slug, nombre in [
                    ("gyr-mestizo", "Gyr Mestizo"),
                    ("carora-f1", "Carora F1"),
                    ("brahman", "Brahman"),
                    ("brahman-rojo", "Brahman Rojo"),
                    ("guzera", "Guzerá"),
                    ("pardo-suizo", "Pardo Suizo"),
                    ("senepol", "Senepol"),
                    ("romosinuano", "Romosinuano"),
                ]:
                    conn.execute(
                        "INSERT OR IGNORE INTO CATALOGO_RAZAS (id_raza, id_finca, nombre_raza, es_personalizada, creado_en) VALUES (?, NULL, ?, 0, ?)",
                        (slug, nombre, ts),
                    )
    except Exception as exc:
        logger.warning("Auto-migración Multi-Finca omitida temporalmente: %s", exc)
