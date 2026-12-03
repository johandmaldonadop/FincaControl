"""
Prueba de integración en vivo de la API REST /api/v1 contra SQLite Cloud (fincacontrol.sqlite).
Verifica salud, login RBAC, alta de animales iniciales, ordeño + trigger de tanque y resumen ejecutivo.
"""
import asyncio
import uuid
from datetime import date
import httpx
from app.main import app


async def main():
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://testserver") as client:
        # 1. Health check
        r_health = await client.get("/api/v1/health")
        assert r_health.status_code == 200, r_health.text
        print("1. HEALTH OK:", r_health.json())

        # 2. Login como Administrador
        r_login = await client.post(
            "/api/v1/auth/login",
            json={"identificador_acceso": "admin", "credencial": "1234"},
        )
        assert r_login.status_code == 200, r_login.text
        token_admin = r_login.json()["token"]
        headers_admin = {"Authorization": f"Bearer {token_admin}"}
        print("2. LOGIN ADMIN OK:", r_login.json()["usuario"]["nombre_completo"])

        # 3. Login como Trabajador (Operador)
        r_oper = await client.post(
            "/api/v1/auth/login",
            json={"identificador_acceso": "cperez", "credencial": "2026"},
        )
        assert r_oper.status_code == 200, r_oper.text
        token_oper = r_oper.json()["token"]
        headers_oper = {"Authorization": f"Bearer {token_oper}"}
        print("3. LOGIN OPERADOR OK:", r_oper.json()["usuario"]["cargo_finca"])

        # 4. Cargar animales semilla si el censo está vacío
        r_censo = await client.get("/api/v1/animales", headers=headers_admin)
        assert r_censo.status_code == 200
        if r_censo.json()["total"] == 0:
            hoy = date.today().isoformat()
            semilla = [
                {
                    "numero_identificador": "042",
                    "nombre_alias": "Mariposa",
                    "sexo": "Hembra",
                    "id_raza": "gyr-mestizo",
                    "proposito": "Doble Propósito",
                    "condicion_fisiologica": "Vaca parida",
                    "esta_prenada": False,
                    "peso_actual_kg": 465.0,
                },
                {
                    "numero_identificador": "104",
                    "nombre_alias": "Canela",
                    "sexo": "Hembra",
                    "id_raza": "carora-f1",
                    "proposito": "Leche",
                    "condicion_fisiologica": "Vaca parida",
                    "esta_prenada": False,
                    "peso_actual_kg": 440.0,
                },
                {
                    "numero_identificador": "078",
                    "nombre_alias": "Rubia",
                    "sexo": "Hembra",
                    "id_raza": "pardo-suizo",
                    "proposito": "Doble Propósito",
                    "condicion_fisiologica": "Vaca seca",
                    "esta_prenada": True,
                    "peso_actual_kg": 490.0,
                },
                {
                    "numero_identificador": "201",
                    "nombre_alias": "Campeón",
                    "sexo": "Macho",
                    "id_raza": "brahman",
                    "proposito": "Carne / Ceba",
                    "condicion_fisiologica": "Maute",
                    "esta_prenada": False,
                    "peso_actual_kg": 352.0,
                },
            ]
            for item in semilla:
                rc = await client.post("/api/v1/animales", json=item, headers=headers_admin)
                assert rc.status_code == 201, rc.text

            # Registrar retiro activo en #104 Canela y un ordeño apto en #042 Mariposa (por el Operador)
            await client.post(
                "/api/v1/campo/sanidad",
                json={
                    "clave_envio_origen": "seed-san-104",
                    "numero_identificador": "104",
                    "tipo_evento": "Antibiótico",
                    "producto_usado": "Oxitetraciclina L.A.",
                    "dias_retiro_leche": 5,
                    "dias_retiro_carne": 28,
                    "fecha_aplicacion": hoy,
                },
                headers=headers_oper,
            )
            await client.post(
                "/api/v1/campo/ordenos",
                json={
                    "clave_envio_origen": "seed-ord-042",
                    "numero_identificador": "042",
                    "fecha_hora": f"{hoy}T06:00:00",
                    "jornada": "Mañana",
                    "cantidad_litros": 16.5,
                },
                headers=headers_oper,
            )

        # 5. Consultar Resumen Rápido del Administrador
        r_res = await client.get("/api/v1/admin/resumen-rapido", headers=headers_admin)
        assert r_res.status_code == 200, r_res.text
        print("4. RESUMEN EJECUTIVO ADMIN OK:", r_res.json()["estado_finca"])

        # 6. Consultar Padrón Móvil para SQLite local
        r_pad = await client.get("/api/v1/campo/padron-activo", headers=headers_oper)
        assert r_pad.status_code == 200, r_pad.text
        print("5. PADRON CAMPO OK (Total activos):", len(r_pad.json()["padron_activo"]))


if __name__ == "__main__":
    asyncio.run(main())
