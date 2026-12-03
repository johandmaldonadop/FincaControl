import json
import os
import threading
import time
import uuid
from pathlib import Path
from typing import Any, Dict, List, Optional
from urllib.parse import urlparse, urlunparse

import sqlitecloud
from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")

SQLITECLOUD_URL = os.getenv("SQLITECLOUD_URL", "").strip()
SQLITECLOUD_DB = os.getenv("SQLITECLOUD_DB", "fincacontrol.sqlite").strip()

_DB_LOCK = threading.RLock()
_RAW_CONN = None


def now_ms() -> int:
    return int(time.time() * 1000)


def _normalize_connection_url(raw_url: str) -> tuple[str, str]:
    parsed = urlparse(raw_url)
    db_name = parsed.path.lstrip("/") if parsed.path and parsed.path != "/" else SQLITECLOUD_DB
    if db_name == "chinook.sqlite":
        db_name = SQLITECLOUD_DB
    clean_url = urlunparse((parsed.scheme, parsed.netloc, "", "", parsed.query, ""))
    return clean_url, db_name


def _establish_raw_connection():
    if not SQLITECLOUD_URL:
        raise RuntimeError("Falta SQLITECLOUD_URL en el archivo .env")
    node_url, db_name = _normalize_connection_url(SQLITECLOUD_URL)
    last_err = None
    for attempt in range(4):
        try:
            conn = sqlitecloud.connect(node_url)
            conn.execute(f"USE DATABASE {db_name};")
            conn.execute("PRAGMA foreign_keys = ON;")
            return conn
        except Exception as exc:
            last_err = exc
            time.sleep(0.6 * (attempt + 1))
    raise last_err


def _get_shared_raw_conn(force_reconnect: bool = False):
    global _RAW_CONN
    if force_reconnect or _RAW_CONN is None:
        if _RAW_CONN is not None:
            try:
                _RAW_CONN.close()
            except Exception:
                pass
        _RAW_CONN = _establish_raw_connection()
    return _RAW_CONN


class ManagedCloudConnection:
    """Proxy seguro sobre la conexión persistente a SQLite Cloud con reconexión automática."""

    def __init__(self):
        _DB_LOCK.acquire()

    def execute(self, sql: str, params: tuple = ()):
        for retry in range(2):
            conn = _get_shared_raw_conn(force_reconnect=(retry > 0))
            try:
                return conn.execute(sql, params) if params else conn.execute(sql)
            except Exception as exc:
                msg = str(exc).lower()
                # Si es un error de integridad/SQL lógico, no reconectar; propagar directo
                if "constraint" in msg or "syntax" in msg or "unique" in msg or "foreign key" in msg:
                    raise
                if retry == 1:
                    raise

    def close(self):
        try:
            _DB_LOCK.release()
        except RuntimeError:
            pass


def get_connection() -> ManagedCloudConnection:
    return ManagedCloudConnection()


def _rows_to_dicts(cursor) -> List[Dict[str, Any]]:
    if not cursor or not cursor.description:
        return []
    cols = [col[0] for col in cursor.description]
    rows = cursor.fetchall()
    return [dict(zip(cols, row)) for row in rows]


def fetch_all(sql: str, params: tuple = ()) -> List[Dict[str, Any]]:
    conn = get_connection()
    try:
        cur = conn.execute(sql, params)
        return _rows_to_dicts(cur)
    finally:
        conn.close()


def fetch_one(sql: str, params: tuple = ()) -> Optional[Dict[str, Any]]:
    rows = fetch_all(sql, params)
    return rows[0] if rows else None


def execute_write(sql: str, params: tuple = ()) -> None:
    conn = get_connection()
    try:
        conn.execute(sql, params)
    finally:
        conn.close()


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
    origen_conectividad: str = "ONLINE_DIRECTO",
    fecha_hora_campo: Optional[int] = None,
) -> str:
    id_historial = f"aud-{uuid.uuid4()}"
    ts_servidor = now_ms()
    ts_campo = fecha_hora_campo if fecha_hora_campo is not None else ts_servidor
    conn.execute(
        """
        INSERT INTO HISTORIAL_ACCIONES (
            id_historial, id_usuario, rol_momento, modulo, tipo_accion,
            entidad_afectada, id_entidad_afectada, datos_json,
            origen_conectividad, fecha_hora_campo, fecha_hora_servidor
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """,
        (
            id_historial,
            id_usuario,
            rol_momento,
            modulo,
            tipo_accion,
            entidad_afectada,
            id_entidad_afectada,
            json.dumps(datos, ensure_ascii=False),
            origen_conectividad,
            ts_campo,
            ts_servidor,
        ),
    )
    return id_historial
