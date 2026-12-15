"""
Inicializador oficial de Base de Datos en SQLite Cloud (Fase A).
Ejecuta las 14 tablas, índices y 3 triggers de schema_sqlite_cloud.sql
e inserta datos semilla idempotentes (Configuración, Tanque, Razas y Usuarios base).
"""
import re
from pathlib import Path

from app.database import get_connection, now_ms, registrar_auditoria
from app.security import hash_credential


def split_sql_statements(sql_text: str):
    """Divide sentencias SQL respetando bloques BEGIN ... END; de los TRIGGERS."""
    cleaned_lines = []
    for line in sql_text.splitlines():
        stripped = line.strip()
        if stripped.startswith("--"):
            continue
        cleaned_lines.append(line)
    cleaned = "\n".join(cleaned_lines)

    statements = []
    buffer = []
    in_trigger = False

    for line in cleaned.splitlines():
        upper = line.strip().upper()
        if upper.startswith("CREATE TRIGGER"):
            in_trigger = True
        buffer.append(line)
        if in_trigger:
            if re.match(r"^END\s*;\s*$", upper):
                statements.append("\n".join(buffer).strip())
                buffer = []
                in_trigger = False
        else:
            if upper.endswith(";"):
                stmt = "\n".join(buffer).strip()
                if stmt:
                    statements.append(stmt)
                buffer = []

    if buffer:
        rem = "\n".join(buffer).strip()
        if rem:
            statements.append(rem)
    return statements


def init_sqlite_cloud():
    schema_path = Path(__file__).resolve().parent / "schema_sqlite_cloud.sql"
    sql_text = schema_path.read_text(encoding="utf-8")
    statements = split_sql_statements(sql_text)

    print("Conectando a SQLite Cloud (fincacontrol.sqlite)...")
    conn = get_connection()
    try:
        for idx, stmt in enumerate(statements, start=1):
            conn.execute(stmt)
        print(f"Esquema ejecutado con éxito ({len(statements)} sentencias DDL/Triggers).")

        ts = now_ms()

        # 1. Seed CONFIGURACION_FINCA
        cur = conn.execute("SELECT COUNT(*) FROM CONFIGURACION_FINCA WHERE id_finca = 'finca-01';")
        if cur.fetchone()[0] == 0:
            conn.execute(
                """
                INSERT INTO CONFIGURACION_FINCA (
                    id_finca, nombre_finca, hierro_oficial, proposito_principal,
                    ubicacion, capacidad_tanque_litros, precio_ref_leche,
                    precio_ref_carne_kg, dias_gestacion_ref, dias_alerta_secado, actualizado_en
                ) VALUES ('finca-01', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    "Hacienda La Esperanza",
                    "Hda. La Esperanza (Iniciales HE)",
                    "Doble Propósito",
                    "Rosario de Perijá, Edo. Zulia",
                    2000.0,
                    0.45,
                    1.85,
                    283,
                    60,
                    ts,
                ),
            )

        # 2. Seed TANQUE_LECHE
        cur = conn.execute("SELECT COUNT(*) FROM TANQUE_LECHE WHERE id_tanque = 'tanque-01';")
        if cur.fetchone()[0] == 0:
            conn.execute(
                """
                INSERT INTO TANQUE_LECHE (
                    id_tanque, id_finca, capacidad_maxima_litros, litros_disponibles,
                    temperatura_celsius, ultima_actualizacion
                ) VALUES ('tanque-01', 'finca-01', 2000.0, 0.0, 4.0, ?)
                """,
                (ts,),
            )

        # 3. Seed CATALOGO_RAZAS (8 razas base)
        razas_base = [
            ("gyr-mestizo", "Gyr Mestizo"),
            ("carora-f1", "Carora F1"),
            ("brahman", "Brahman"),
            ("brahman-rojo", "Brahman Rojo"),
            ("guzera", "Guzerá"),
            ("pardo-suizo", "Pardo Suizo"),
            ("senepol", "Senepol"),
            ("romosinuano", "Romosinuano"),
        ]
        for slug, nombre in razas_base:
            conn.execute(
                """
                INSERT OR IGNORE INTO CATALOGO_RAZAS (id_raza, nombre_raza, es_personalizada, creado_en)
                VALUES (?, ?, 0, ?)
                """,
                (slug, nombre, ts),
            )

        # 4. Seed USUARIOS iniciales (1 Admin + 2 Trabajadores de prueba)
        cur = conn.execute("SELECT COUNT(*) FROM USUARIOS;")
        if cur.fetchone()[0] == 0:
            admin_id = "usr-admin-01"
            conn.execute(
                """
                INSERT INTO USUARIOS (
                    id_usuario, nombre_completo, cedula_telefono, cargo_finca,
                    identificador_acceso, credencial_hash, rol, activo, creado_por_usuario, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, 'ADMINISTRADOR', 1, NULL, ?)
                """,
                (
                    admin_id,
                    "Administrador Principal",
                    "V-00.000.001",
                    "Administrador / Propietario",
                    "admin",
                    hash_credential("1234"),
                    ts,
                ),
            )
            conn.execute(
                """
                INSERT INTO USUARIOS (
                    id_usuario, nombre_completo, cedula_telefono, cargo_finca,
                    identificador_acceso, credencial_hash, rol, activo, creado_por_usuario, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, 'OPERADOR', 1, ?, ?)
                """,
                (
                    "usr-oper-01",
                    "Carlos Pérez",
                    "V-23.412.880",
                    "Ordeñador (Vaquera)",
                    "cperez",
                    hash_credential("2026"),
                    admin_id,
                    ts,
                ),
            )
            conn.execute(
                """
                INSERT INTO USUARIOS (
                    id_usuario, nombre_completo, cedula_telefono, cargo_finca,
                    identificador_acceso, credencial_hash, rol, activo, creado_por_usuario, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, 'OPERADOR', 1, ?, ?)
                """,
                (
                    "usr-oper-02",
                    "Pedro Pérez",
                    "V-25.119.304",
                    "Corralero / Pesador (Manga)",
                    "pperez",
                    hash_credential("2026"),
                    admin_id,
                    ts,
                ),
            )
            registrar_auditoria(
                conn,
                id_usuario=admin_id,
                rol_momento="ADMINISTRADOR",
                modulo="Configuración",
                tipo_accion="Inicialización de Clúster SQLite Cloud",
                entidad_afectada="CONFIGURACION_FINCA",
                id_entidad_afectada="1",
                datos={"mensaje": "14 tablas, índices, 3 triggers y datos semilla inicializados."},
            )

        # Verificar tablas y triggers creados en SQLite Cloud
        cur_tables = conn.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name;"
        )
        tablas = [r[0] for r in cur_tables.fetchall()]

        cur_triggers = conn.execute("SELECT name FROM sqlite_master WHERE type='trigger' ORDER BY name;")
        triggers = [r[0] for r in cur_triggers.fetchall()]

        print(f"Tablas en SQLite Cloud ({len(tablas)}): {', '.join(tablas)}")
        print(f"Triggers activos ({len(triggers)}): {', '.join(triggers)}")
    finally:
        conn.close()


if __name__ == "__main__":
    init_sqlite_cloud()
