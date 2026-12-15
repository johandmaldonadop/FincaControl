import os
import sqlite3
import sys
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.database import close_pool  # noqa: E402
from app.main import app  # noqa: E402
from app.security import invalidate_user_cache  # noqa: E402


def _init_temp_sqlite(db_path: Path) -> None:
    schema_sql = (BACKEND_DIR / "schema_sqlite_cloud.sql").read_text(encoding="utf-8")
    conn = sqlite3.connect(str(db_path))
    try:
        conn.executescript(schema_sql)
        conn.execute(
            """
            INSERT INTO CATALOGO_RAZAS (id_raza, nombre_raza, es_personalizada, creado_en)
            VALUES ('raz-carora', 'Carora F1', 0, 1700000000000)
            """
        )
        conn.commit()
    finally:
        conn.close()


@pytest.fixture()
def client(tmp_path, monkeypatch):
    db_file = tmp_path / "fincacontrol_test.sqlite"
    _init_temp_sqlite(db_file)
    close_pool()
    invalidate_user_cache()
    monkeypatch.setenv("SQLITE_LOCAL_PATH", str(db_file))
    with TestClient(app) as tc:
        yield tc
    close_pool()
    invalidate_user_cache()


def _bootstrap_admin(client: TestClient) -> dict:
    res = client.post(
        "/api/v1/auth/bootstrap-inicial",
        json={
            "nombre_completo": "Propietario Test",
            "cargo_finca": "Propietario",
            "identificador_acceso": "admin",
            "credencial": "123456",
            "configuracion": {
                "nombre_finca": "Hato Prueba",
                "hierro_oficial": "HP",
                "proposito_principal": "Doble Propósito",
                "ubicacion": "Zulia",
                "capacidad_tanque_litros": 1000,
                "precio_ref_leche": 0.50,
                "precio_ref_carne_kg": 2.00,
                "dias_gestacion_ref": 283,
                "dias_alerta_secado": 60,
            },
        },
    )
    assert res.status_code == 200, res.text
    return res.json()


def test_multifinca_unicidad_global_y_aislamiento_estricto(client: TestClient):
    # 1. Antes de registrar, @admin está disponible
    r_disp_antes = client.get("/api/v1/auth/disponible", params={"login": "admin"})
    assert r_disp_antes.status_code == 200
    assert r_disp_antes.json()["disponible"] is True

    first = _bootstrap_admin(client)
    assert first["token"]
    assert first["refresh_token"]
    h_finca1 = {"Authorization": f"Bearer {first['token']}"}

    # Crear trabajador @pedro y vaca #042 en Finca 1
    r_pedro = client.post(
        "/api/v1/usuarios",
        headers=h_finca1,
        json={
            "nombre_completo": "Pedro Finca 1",
            "cargo_finca": "Ordeñador",
            "identificador_acceso": "pedro",
            "credencial": "1111",
            "rol": "OPERADOR",
        },
    )
    assert r_pedro.status_code == 201
    assert (
        client.post(
            "/api/v1/animales",
            headers=h_finca1,
            json={
                "numero_identificador": "042",
                "nombre_alias": "Mariposa Finca 1",
                "sexo": "Hembra",
                "id_raza": "raz-carora",
                "condicion_fisiologica": "Vaca parida",
                "peso_actual_kg": 460,
            },
        ).status_code
        == 201
    )

    # 2. Verificación global case-insensitive: tanto @ADMIN como @pedro ya están ocupados
    assert client.get("/api/v1/auth/disponible", params={"login": "ADMIN"}).json()["disponible"] is False
    assert client.get("/api/v1/auth/disponible", params={"login": "pedro"}).json()["disponible"] is False

    # 3. Intentar crear otra cuenta con @admin o @ADMIN devuelve 409 Conflict y JAMÁS sobrescribe Hato Prueba
    dup_owner = client.post(
        "/api/v1/auth/bootstrap-inicial",
        json={
            "nombre_completo": "Otro Jose",
            "identificador_acceso": "ADMIN",
            "credencial": "999999",
            "configuracion": {
                "nombre_finca": "Finca Sobrescrita Prohibida",
                "hierro_oficial": "XX",
                "proposito_principal": "Carne",
                "capacidad_tanque_litros": 500,
                "precio_ref_leche": 0.40,
                "precio_ref_carne_kg": 1.80,
            },
        },
    )
    assert dup_owner.status_code == 409
    cfg_finca1 = client.get("/api/v1/configuracion", headers=h_finca1).json()
    assert cfg_finca1["configuracion"]["nombre_finca"] == "Hato Prueba"

    # Crear una raza personalizada en Finca 1
    assert (
        client.post(
            "/api/v1/razas",
            headers=h_finca1,
            json={"nombre_raza": "Guzerá Lechero F1"},
        ).status_code
        == 201
    )

    # 4. Opción B Multi-Finca: una segunda finca con usuario único (@carlos_hato2) se crea aislada
    second = client.post(
        "/api/v1/auth/bootstrap-inicial",
        json={
            "nombre_completo": "Carlos Segunda Finca",
            "cargo_finca": "Propietario",
            "identificador_acceso": "carlos_hato2",
            "credencial": "654321",
            "configuracion": {
                "nombre_finca": "Hato La Esperanza",
                "hierro_oficial": "HLE",
                "proposito_principal": "Leche",
                "capacidad_tanque_litros": 1800,
                "precio_ref_leche": 0.55,
                "precio_ref_carne_kg": 2.10,
            },
        },
    )
    assert second.status_code == 200, second.text
    assert second.json()["usuario"]["id_finca"] != first["usuario"]["id_finca"]
    h_finca2 = {"Authorization": f"Bearer {second.json()['token']}"}

    # Finca 2 no ve animales, razas personalizadas ni usuarios de Finca 1, y puede registrar su propia vaca #042
    assert (
        client.get("/api/v1/configuracion", headers=h_finca2).json()["configuracion"]["nombre_finca"]
        == "Hato La Esperanza"
    )
    assert client.get("/api/v1/animales", headers=h_finca2).json()["total"] == 0
    razas_f2 = [r["nombre_raza"] for r in client.get("/api/v1/razas", headers=h_finca2).json()["razas"]]
    assert "Guzerá Lechero F1" not in razas_f2
    assert (
        client.post(
            "/api/v1/animales",
            headers=h_finca2,
            json={
                "numero_identificador": "042",
                "nombre_alias": "Estrella Finca 2",
                "sexo": "Hembra",
                "id_raza": "raz-carora",
                "condicion_fisiologica": "Vaca parida",
                "peso_actual_kg": 440,
            },
        ).status_code
        == 201
    )

    # Tampoco se permite que Finca 2 cree un trabajador con un @usuario ya usado en Finca 1 (@pedro o @admin)
    dup_worker = client.post(
        "/api/v1/usuarios",
        headers=h_finca2,
        json={
            "nombre_completo": "Otro Pedro",
            "cargo_finca": "Corralero",
            "identificador_acceso": "PEDRO",
            "credencial": "2222",
            "rol": "OPERADOR",
        },
    )
    assert dup_worker.status_code == 409


def test_refresh_token_rota_sesion_y_rechaza_uso_cruzado(client: TestClient):
    boot = _bootstrap_admin(client)
    access = boot["token"]
    refresh = boot["refresh_token"]

    # Refresh token válido renueva sesión
    ref = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh})
    assert ref.status_code == 200, ref.text
    data = ref.json()
    assert data["token"]
    assert data["refresh_token"] != refresh

    # Un access token no puede usarse en /auth/refresh
    bad_ref = client.post("/api/v1/auth/refresh", json={"refresh_token": access})
    assert bad_ref.status_code == 401

    # Un refresh token no puede usarse como Bearer en endpoints protegidos
    bad_me = client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {refresh}"})
    assert bad_me.status_code == 401


def test_rbac_operador_bloqueado_y_suspension_invalida_cache(client: TestClient):
    boot = _bootstrap_admin(client)
    h_admin = {"Authorization": f"Bearer {boot['token']}"}

    r_create = client.post(
        "/api/v1/usuarios",
        headers=h_admin,
        json={
            "nombre_completo": "Pedro Ordeñador",
            "cargo_finca": "Ordeñador",
            "identificador_acceso": "pedro",
            "credencial": "1111",
            "rol": "OPERADOR",
        },
    )
    assert r_create.status_code == 201, r_create.text
    id_pedro = r_create.json()["id_usuario"]

    r_login = client.post(
        "/api/v1/auth/login",
        json={"identificador_acceso": "pedro", "credencial": "1111"},
    )
    assert r_login.status_code == 200
    h_op = {"Authorization": f"Bearer {r_login.json()['token']}"}

    # Operador puede consultar su perfil pero NO finanzas ni auditoría
    assert client.get("/api/v1/auth/me", headers=h_op).status_code == 200
    assert client.get("/api/v1/finanzas", headers=h_op).status_code == 403
    assert client.get("/api/v1/admin/historial", headers=h_op).status_code == 403

    # Al suspender al operador, el caché TTL se invalida inmediatamente
    r_susp = client.patch(
        f"/api/v1/usuarios/{id_pedro}/estado",
        headers=h_admin,
        json={"activo": False},
    )
    assert r_susp.status_code == 200
    assert client.get("/api/v1/auth/me", headers=h_op).status_code == 403


def test_venta_leche_atomicidad_y_kpis_sql(client: TestClient):
    boot = _bootstrap_admin(client)
    h_admin = {"Authorization": f"Bearer {boot['token']}"}

    r_ani = client.post(
        "/api/v1/animales",
        headers=h_admin,
        json={
            "numero_identificador": "042",
            "nombre_alias": "Mariposa",
            "sexo": "Hembra",
            "id_raza": "raz-carora",
            "condicion_fisiologica": "Vaca parida",
            "peso_actual_kg": 450,
        },
    )
    assert r_ani.status_code == 201

    # Duplicado en censo activo devuelve 409 Conflict limpio
    r_dup = client.post(
        "/api/v1/animales",
        headers=h_admin,
        json={
            "numero_identificador": "042",
            "nombre_alias": "Duplicada",
            "sexo": "Hembra",
            "id_raza": "raz-carora",
            "condicion_fisiologica": "Vaca parida",
            "peso_actual_kg": 430,
        },
    )
    assert r_dup.status_code == 409

    r_ord = client.post(
        "/api/v1/campo/ordenos",
        headers=h_admin,
        json={
            "clave_envio_origen": "ord-key-1",
            "numero_identificador": "042",
            "fecha_hora": "2026-12-13T06:00:00",
            "jornada": "Mañana",
            "cantidad_litros": 20.0,
        },
    )
    assert r_ord.status_code == 201
    assert r_ord.json()["litros_tanque_actual"] == 20.0

    r_v1 = client.post(
        "/api/v1/ventas/leche",
        headers=h_admin,
        json={
            "fecha_despacho": "2026-12-13",
            "litros_vendidos": 15.0,
            "precio_unitario_litro": 0.50,
            "comprador_destino": "Quesera Norte",
        },
    )
    assert r_v1.status_code == 201
    assert r_v1.json()["litros_restantes_tanque"] == 5.0

    # Intento de sobreventa (> 5 L restantes) rechazado con 422 sin dejar asiento fantasma
    r_v2 = client.post(
        "/api/v1/ventas/leche",
        headers=h_admin,
        json={
            "fecha_despacho": "2026-12-13",
            "litros_vendidos": 10.0,
            "precio_unitario_litro": 0.50,
            "comprador_destino": "Quesera Norte",
        },
    )
    assert r_v2.status_code == 422

    r_egr = client.post(
        "/api/v1/finanzas",
        headers=h_admin,
        json={
            "tipo_movimiento": "Egreso",
            "categoria": "Alimentación y Suplementos",
            "monto": 4.00,
            "fecha_transaccion": "2026-12-13",
            "descripcion": "Sal mineral",
        },
    )
    assert r_egr.status_code == 201

    fin = client.get("/api/v1/finanzas", headers=h_admin).json()
    assert fin["kpis"]["total_ingresos"] == 7.5
    assert fin["kpis"]["total_egresos"] == 4.0
    assert fin["kpis"]["utilidad_neta"] == 3.5
    assert fin["kpis"]["costo_directo_por_litro"] == 0.2


def test_bloqueo_sanitario_canal_y_colision_parto_offline(client: TestClient):
    boot = _bootstrap_admin(client)
    h_admin = {"Authorization": f"Bearer {boot['token']}"}

    client.post(
        "/api/v1/animales",
        headers=h_admin,
        json={
            "numero_identificador": "104",
            "nombre_alias": "Canela",
            "sexo": "Hembra",
            "id_raza": "raz-carora",
            "condicion_fisiologica": "Vaca seca",
            "esta_prenada": True,
            "peso_actual_kg": 440,
        },
    )
    client.post(
        "/api/v1/campo/sanidad",
        headers=h_admin,
        json={
            "clave_envio_origen": "san-key-1",
            "numero_identificador": "104",
            "tipo_evento": "Antibiótico",
            "producto_usado": "Oxitetraciclina L.A.",
            "dias_retiro_leche": 7,
            "dias_retiro_carne": 28,
            "fecha_aplicacion": "2026-12-13",
        },
    )

    # Retiro de carne vigente bloquea venta en canal con 422
    r_canal = client.post(
        "/api/v1/ventas/canal",
        headers=h_admin,
        json={
            "numero_identificador": "104",
            "fecha_beneficio": "2026-12-15",
            "peso_vivo_kg": 440,
            "rendimiento_canal_pct": 53,
            "precio_kg": 2.0,
            "comprador_matadero": "Frigorífico",
        },
    )
    assert r_canal.status_code == 422

    # Parto offline con colisión de arete (#104 ya existe) asigna sufijo -PEND sin perder nacimiento
    r_parto = client.post(
        "/api/v1/campo/reproduccion",
        headers=h_admin,
        json={
            "clave_envio_origen": "rep-key-1",
            "numero_hembra": "104",
            "tipo_evento": "Parto",
            "fecha_evento": "2026-12-13",
            "resultado": "Parto eutócico normal",
            "origen_conectividad": "OFFLINE_SINCRONIZADO",
            "datos_cria": {
                "numero_identificador": "104",
                "nombre_alias": "Lucerito",
                "sexo": "Hembra",
                "id_raza": "raz-carora",
                "peso_nacer_kg": 33.0,
            },
        },
    )
    assert r_parto.status_code == 201, r_parto.text
    assert r_parto.json()["condicion_madre_actualizada"] == "Vaca parida"
    assert r_parto.json()["id_cria_generada"]


def test_validacion_iso_paginacion_health_y_delta_sync(client: TestClient):
    boot = _bootstrap_admin(client)
    h_admin = {"Authorization": f"Bearer {boot['token']}"}

    r_health = client.get("/api/v1/health")
    assert r_health.status_code == 200
    assert r_health.json()["status"] == "ok"
    assert r_health.json()["tablas_activas"] == 14

    r_bad_date = client.post(
        "/api/v1/campo/pesajes",
        headers=h_admin,
        json={
            "clave_envio_origen": "pes-bad-1",
            "numero_identificador": "042",
            "fecha_pesaje": "fecha-invalida",
            "peso_kg": 300,
        },
    )
    assert r_bad_date.status_code == 422

    r_bad_limit = client.get("/api/v1/campo/ordenos?limit=500", headers=h_admin)
    assert r_bad_limit.status_code == 422

    r_delta = client.get(
        "/api/v1/campo/padron-activo?since=9999999999999", headers=h_admin
    )
    assert r_delta.status_code == 200
    assert r_delta.json()["es_delta"] is True
    assert r_delta.json()["padron_activo"] == []
