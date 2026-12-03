# 🌐 FincaControl — Backend API Central (`/api/v1` + SQLite Cloud)

Servidor **FastAPI** conectado a **SQLite Cloud (`fincacontrol.sqlite`)** como Fuente Única de Verdad (*Single Source of Truth*), implementando las **14 tablas, índices condicionales y 3 triggers** especificados en `../DIAGRAMA_UML_SQLITE_CLOUD.md`.

---

## 🚀 Cómo iniciar el servidor API en tu PC

```powershell
cd backend
.\.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000 --reload
```

* **Documentación interactiva (Swagger UI):** http://127.0.0.1:8000/docs
* **Verificación de salud (SQLite Cloud en vivo):** http://127.0.0.1:8000/api/v1/health

---

## 🔑 Credenciales Iniciales de Prueba (Semilla en `USUARIOS`)

| Rol (`RBAC`) | Usuario (`identificador_acceso`) | PIN / Contraseña | Cargo en Finca |
| :--- | :--- | :--- | :--- |
| **ADMINISTRADOR** | `admin` | `1234` | Administrador / Propietario |
| **OPERADOR** (Trabajador) | `cperez` | `2026` | Ordeñador (Vaquera) |
| **OPERADOR** (Trabajador) | `pperez` | `2026` | Corralero / Pesador (Manga) |

---

## 📡 Resumen de Endpoints Disponibles (`/api/v1`)

* **Autenticación y Usuarios (`HU-21`):**
  * `POST /api/v1/auth/login` • `GET /api/v1/auth/me`
  * `GET /api/v1/usuarios` • `POST /api/v1/usuarios` • `PUT /api/v1/usuarios/{id}` • `PATCH /api/v1/usuarios/{id}/estado`
* **Configuración, Razas y Censo Bovino:**
  * `GET /api/v1/configuracion` • `PUT /api/v1/configuracion`
  * `GET /api/v1/razas` • `POST /api/v1/razas`
  * `GET /api/v1/animales` • `GET /api/v1/animales/{id_animal}` • `POST /api/v1/animales`
* **Operaciones de Campo (Idempotentes + Cola Offline FIFO):**
  * `GET /api/v1/campo/padron-activo` *(descarga ligera para SQLite móvil)*
  * `GET / POST /api/v1/campo/ordenos`
  * `GET / POST /api/v1/campo/pesajes`
  * `GET / POST /api/v1/campo/sanidad`
  * `GET / POST /api/v1/campo/reproduccion` *(incluye alta automática de cría en `Parto`)*
  * `POST /api/v1/campo/sincronizar-lote` *(despacho FIFO de `cola_envios_campo`)*
* **Ventas Comerciales, Finanzas, Resumen Ejecutivo y Auditoría:**
  * `GET / POST /api/v1/ventas/leche`
  * `GET / POST /api/v1/ventas/canal` *(valida retiro cárnico y libera N° Identificador)*
  * `GET / POST /api/v1/finanzas`
  * `GET /api/v1/admin/resumen-rapido`
  * `GET /api/v1/admin/historial`
