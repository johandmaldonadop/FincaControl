# 🛠️ Plan Integral de Mejoras Técnicas — FincaControl

> **Sistema Integral de Gestión Ganadera para Fincas de Doble Propósito (Leche y Carne)**  
> **Equipo de Desarrollo:** Johan Maldonado – José Chacón  
> **Arquitectura Auditada:** Frontend Flutter (`MVVM + Repository + sqflite`) ➔ Backend FastAPI (`/api/v1`) ➔ Base de Datos Central `SQLite Cloud` (14 tablas + 3 triggers) + `SQLite Local` móvil (3 tablas Outbox FIFO)  
> **Fecha de Auditoría:** 08 de diciembre de 2026

### 🏷️ Leyenda de Prioridades

| Etiqueta | Significado | Criterio |
| :--- | :--- | :--- |
| 🔴 **P0 Crítico** | Seguridad e Integridad de Datos | Riesgo de brecha de acceso, credenciales expuestas, datos corruptos o transacciones incompletas. |
| 🟠 **P1 Alto** | Concurrencia, Latencia y Módulos Clave | Cuellos de botella de red/locks, consumo excesivo de recursos o pantallas administrativas pendientes. |
| 🟡 **P2 Medio** | Mantenibilidad y Calidad | Refactorización de código monolítico, optimizaciones locales y suite de pruebas automatizadas. |
| 🔵 **P3 Evolutivo** | DevOps y Escalabilidad | Integración continua (CI), contenerización, HTTPS productivo y políticas de respaldo. |

---

<a id="indice"></a>
## 📑 Índice Navegable

1. [Panorama Arquitectónico Actual y Diagnóstico](#panorama)
2. [Bloque 1: Seguridad y Control de Acceso (Frontend + Backend) — `MEJ-01` a `MEJ-03`](#bloque-1)
3. [Bloque 2: Base de Datos SQLite Cloud e Integridad Transaccional — `MEJ-04` a `MEJ-07`](#bloque-2)
4. [Bloque 3: Backend FastAPI (Rendimiento, Observabilidad y Arquitectura) — `MEJ-08` a `MEJ-10`](#bloque-3)
5. [Bloque 4: Frontend Flutter (Rendimiento, Refactorización y Módulos Pendientes) — `MEJ-11` a `MEJ-14`](#bloque-4)
6. [Bloque 5: Pruebas Automatizadas, Calidad y Despliegue — `MEJ-15` a `MEJ-17`](#bloque-5)
7. [Hoja de Ruta por Fases y Checklist de Seguimiento](#hoja-ruta)

---

<a id="panorama"></a>
## 1. 🏗️ Panorama Arquitectónico Actual y Diagnóstico

La arquitectura de **FincaControl** implementa un modelo Cliente–Servidor de 3 capas con persistencia dual asimétrica:

```mermaid
flowchart LR
    subgraph FE["📱 Capa 1: Frontend Flutter (MVVM + Repository)"]
        direction TB
        V["Views (Material UI)<br/>Admin / Operador"]
        VM["AppViewModel<br/>(ChangeNotifier + Timer 20s)"]
        REPO["FincaRepository<br/>(Índices O(1) + Outbox FIFO)"]
        LDB["LocalSqliteService<br/>(sqflite: 3 tablas)"]
        APIC["ApiService<br/>(HTTP / JSON / JWT)"]
        V --> VM --> REPO
        REPO --> LDB
        REPO --> APIC
    end

    subgraph BE["⚙️ Capa 2: Backend FastAPI (/api/v1)"]
        direction TB
        MW["FastAPI + CORS<br/>+ Guards JWT/RBAC"]
        R["Routers por Dominio<br/>auth | core | campo | comercial"]
        SCH["Pydantic v2<br/>(Schemas)"]
        DAL["database.py<br/>(SQL directo + Auditoría)"]
        MW --> R --> SCH
        R --> DAL
    end

    subgraph DB["☁️ Capa 3: Base de Datos Central"]
        direction TB
        SQLC[("SQLite Cloud<br/>14 Tablas + 3 Triggers<br/>Single Source of Truth")]
    end

    APIC <-->|"REST /api/v1<br/>JSON + Bearer JWT"| MW
    DAL <-->|"SDK sqlitecloud<br/>SQL Parametrizado"| SQLC
```

### Balance General de la Revisión

| Fortalezas Consolidadas ✅ | Principales Brechas Detectadas ⚠️ |
| :--- | :--- |
| Consultas SQL parametrizadas con `?` (prevención de SQL Injection). | Ausencia de transacciones explícitas (`BEGIN IMMEDIATE` / `COMMIT` / `ROLLBACK`) en operaciones compuestas. |
| Idempotencia en operaciones de campo mediante `clave_envio_origen UNIQUE`. | Endpoint público `bootstrap-inicial` capaz de sobrescribir un administrador existente. |
| Índice parcial `uq_numero_id_activo` y triggers de tanque/canal funcionales en SQLite Cloud. | Conexión global única serializada con `_DB_LOCK` (`RLock`) y round-trips redundantes hacia la nube. |
| Arquitectura móvil asimétrica (3 tablas locales) con índices `O(1)` y cola FIFO para operar sin señal. | Credenciales y JWT persistidos sin cifrar en `SharedPreferences`; polling agresivo cada 20 s y vistas de Finanzas/Auditoría aún pendientes en Flutter. |

[⬆ Volver al Índice](#indice)

---

<a id="bloque-1"></a>
## 2. 🔐 Bloque 1: Seguridad y Control de Acceso (Frontend + Backend)

### `MEJ-01` (🔴 P0 Crítico) — Cierre del endpoint `POST /api/v1/auth/bootstrap-inicial`
* **Archivo afectado:** [`backend/app/routers/auth_users.py`](../../backend/app/routers/auth_users.py#L23-L76)
* **Problema:** El endpoint es público (sin token) y si detecta un usuario existente ejecuta `UPDATE USUARIOS SET credencial_hash = ..., rol = 'ADMINISTRADOR' ...` emitiendo inmediatamente un token JWT de `ADMINISTRADOR`. Cualquier atacante que conozca la URL de la API podría secuestrar la cuenta principal de la finca y sobrescribir la configuración global.
* **Solución técnica:**
  1. Verificar dentro de una transacción `BEGIN IMMEDIATE` cuántos administradores activos existen en `USUARIOS` (`SELECT COUNT(*) FROM USUARIOS WHERE rol = 'ADMINISTRADOR' AND activo = 1`).
  2. Permitir el `bootstrap-inicial` sin autenticación **únicamente cuando el conteo sea `0`** (primera instalación virgen).
  3. Si ya existe al menos un administrador activo, rechazar cualquier llamada anónima con `HTTP 403 Forbidden` (o `HTTP 409 Conflict`) y exigir autenticación `require_admin` para modificaciones posteriores.

### `MEJ-02` (🔴 P0 Crítico) — Eliminar credenciales en texto plano y JWT en `SharedPreferences`
* **Archivo afectado:** [`fincacontrol_app/lib/data/repositories/finca_repository.dart`](../../fincacontrol_app/lib/data/repositories/finca_repository.dart#L33-L64) (y líneas 467–472)
* **Problema:**
  * `_kSyncCred` almacena el PIN o contraseña del usuario en texto plano dentro de `SharedPreferences` (XML/plist sin cifrar en disco).
  * `_kJwtToken` también se guarda en `SharedPreferences`.
  * `calcularHashOffline` usa `SHA-256` rápido con salt estático (`'fincacontrol_auth_v2::'`), vulnerable a fuerza bruta offline sobre PINes cortos (4–6 dígitos).
* **Solución técnica:**
  1. Incorporar el paquete `flutter_secure_storage` (respaldado por Android Keystore / iOS Keychain) para almacenar exclusivamente tokens de sesión y claves derivadas locales.
  2. Eliminar `_kSyncCred` por completo; bajo ninguna circunstancia debe persistirse la credencial en texto plano.
  3. Implementar **Refresh Tokens** rotatorios en el backend (`POST /api/v1/auth/refresh`) para renovar el JWT cuando el teléfono recupere señal sin necesidad de reenviar la contraseña guardada.
  4. Fortalecer la validación offline usando PBKDF2/Argon2 con salt aleatorio por cuenta guardado en almacenamiento seguro.

### `MEJ-03` (🟠 P1 Alto) — Endurecimiento de configuración de producción (JWT, CORS y `db_name`)
* **Archivos afectados:**
  * [`backend/app/security.py`](../../backend/app/security.py#L12)
  * [`backend/app/main.py`](../../backend/app/main.py#L17-L23)
  * [`backend/app/database.py`](../../backend/app/database.py#L44)
* **Problema:**
  * `JWT_SECRET` cae en un valor predecible por defecto (`"fincacontrol_dev_secret_2026"`) si falta en `.env`.
  * `CORSMiddleware` combina `allow_origins=["*"]` con `allow_credentials=True` (configuración insegura e inválida según especificación CORS).
  * `USE DATABASE {db_name};` interpola directamente el nombre de base de datos sin validación de formato.
* **Solución técnica:**
  1. Leer variable `APP_ENV`; si es `production` y `JWT_SECRET` no está definido o tiene menos de 32 caracteres, abortar el arranque del servidor.
  2. Configurar `CORS_ALLOWED_ORIGINS` desde `.env` (lista explícita de orígenes en producción) y restringir `allow_credentials=False` si se usa `*` en desarrollo.
  3. Validar `db_name` al inicio con la expresión regular estricta `^[a-zA-Z0-9._-]+$` antes de usarlo en cualquier sentencia de selección de base de datos.

[⬆ Volver al Índice](#indice)

---

<a id="bloque-2"></a>
## 3. 🗄️ Bloque 2: Base de Datos SQLite Cloud e Integridad Transaccional

### `MEJ-04` (🔴 P0 Crítico) — Transacciones atómicas (`BEGIN IMMEDIATE / COMMIT / ROLLBACK`)
* **Archivos afectados:**
  * [`backend/app/database.py`](../../backend/app/database.py#L65-L92)
  * [`backend/app/routers/comercial_admin.py`](../../backend/app/routers/comercial_admin.py#L47-L101) (y líneas 165–226)
  * [`backend/app/routers/campo_ops.py`](../../backend/app/routers/campo_ops.py#L314-L367) (y líneas 477–560)
  * [`backend/app/routers/auth_users.py`](../../backend/app/routers/auth_users.py#L56-L178)
* **Problema:** Actualmente cada `conn.execute(...)` se ejecuta en modo *autocommit*. Un fallo de red o restricción SQL en medio de una operación multipaso deja la base de datos inconsistente:
  * **Venta de leche / Venta a canal:** si falla el `INSERT` de la venta, queda registrado un ingreso fantasma en `TRANSACCIONES_FINANCIERAS`.
  * **Parto con cría:** pueden crearse filas huérfanas en `ANIMALES` sin su `EVENTOS_REPRODUCTIVOS` ni actualización de la madre.
  * **Sanidad por lote:** puede quedar aplicado el tratamiento solo a la mitad de los animales del lote.
* **Solución técnica:**
  1. Implementar un context manager `with transaction() as conn:` en `database.py` que ejecute `BEGIN IMMEDIATE`, haga `COMMIT` al salir sin errores y ejecute `ROLLBACK` ante cualquier excepción.
  2. **Regla estricta:** desactivar la reconexión y el reintento automático dentro de `execute()` cuando exista una transacción abierta (reconectar a mitad de una transacción destruiría la atomicidad).

### `MEJ-05` (🔴 P0 Crítico) — Eliminar condiciones de carrera (TOCTOU) en validaciones
* **Archivos afectados:**
  * [`backend/app/routers/comercial_admin.py`](../../backend/app/routers/comercial_admin.py#L34-L47)
  * [`backend/app/routers/core_finca.py`](../../backend/app/routers/core_finca.py#L234-L281)
  * [`backend/app/routers/auth_users.py`](../../backend/app/routers/auth_users.py#L285-L299)
  * [`backend/app/routers/campo_ops.py`](../../backend/app/routers/campo_ops.py#L63-L95)
* **Problema:** Los endpoints validan con `fetch_one(...)` (que adquiere y suelta `_DB_LOCK`) y luego abren otra conexión para insertar. Entre ambos pasos dos peticiones concurrentes pueden:
  * Vender el mismo stock del tanque de leche dos veces (generando doble ingreso contable mientras el trigger `MAX(0.0, ...)` oculta el saldo negativo).
  * Pasar ambas el chequeo de unicidad (`numero_identificador`, `identificador_acceso`, `clave_envio_origen`) y colisionar en `INSERT`, devolviendo `HTTP 500` en lugar de `409 Conflict` o respuesta idempotente.
* **Solución técnica:**
  1. Mover la lectura de validación y la escritura dentro de la **misma transacción `BEGIN IMMEDIATE`**.
  2. Agregar protección adicional en `VENTAS_LECHE` haciendo actualización condicional o chequeo atómico de saldo antes del `INSERT`.
  3. Capturar errores de restricción `UNIQUE` / `CHECK` para devolver `HTTP 409 Conflict` (o consultar y devolver el registro previo en flujos idempotentes).

### `MEJ-06` (🟠 P1 Alto) — Pool de conexiones a SQLite Cloud y reintentos seguros
* **Archivo afectado:** [`backend/app/database.py`](../../backend/app/database.py#L19-L20) (y líneas 36–92)
* **Problema:**
  * Existe una única conexión global `_RAW_CONN` serializada con `_DB_LOCK` (`RLock`), por lo que la API atiende **una sola consulta SQL a la vez** en todo el servidor.
  * Si hay un microcorte de red, `_establish_raw_connection` duerme hasta `6.0 s` (`0.6 + 1.2 + 1.8 + 2.4`) reteniendo el lock global y congelando a todos los demás usuarios.
  * La clase `ManagedCloudConnection` no implementa `__enter__`/`__exit__`, y el reintento automático en escrituras sin `clave_envio_origen` puede duplicar registros si el servidor remoto sí ejecutó la sentencia pero falló la respuesta.
* **Solución técnica:**
  1. Reemplazar `_RAW_CONN` por un **pool acotado de conexiones** (`queue.Queue` de 4–8 conexiones reutilizables con verificación de salud y renovación si expiran).
  2. Convertir la conexión en context manager obligatorio (`with get_connection() as conn:`) para garantizar liberación segura del recurso.
  3. Configurar timeouts explícitos de socket/SDK en `sqlitecloud.connect(...)`.
  4. Restringir reintentos automáticos únicamente a **lecturas idempotentes (`SELECT`)** ante errores reales de transporte/red clasificados por las excepciones del SDK (no por substrings frágiles de texto).

### `MEJ-07` (🟡 P2 Medio) — Optimización del driver y migraciones versionadas
* **Archivos afectados:**
  * [`backend/app/database.py`](../../backend/app/database.py#L27-L44) (y líneas 112–114)
  * [`backend/schema_sqlite_cloud.sql`](../../backend/schema_sqlite_cloud.sql)
  * [`backend/init_db.py`](../../backend/init_db.py#L193)
* **Problema:**
  * `fetch_one` delega en `fetch_all()` (`cur.fetchall()`), trayendo todas las filas aunque descarte todo salvo la primera.
  * `_normalize_connection_url` quita el nombre de la BD del path y luego obliga a ejecutar `USE DATABASE {db_name};` en cada conexión (un round-trip extra).
  * `init_db.py` solo sirve para creación inicial; no existe registro de versiones para aplicar futuros `ALTER TABLE` sin perder datos. Además, el conteo de tablas en `init_db.py` no excluye `_sqliteai_%` como sí hace `/api/v1/health`.
* **Solución técnica:**
  1. Implementar `fetch_one` usando `cur.fetchone()` directamente sobre el cursor.
  2. Pasar la base de datos directamente en la URL normalizada cuando el SDK lo soporte para ahorrar el comando `USE DATABASE` en cada handshake.
  3. Añadir una tabla `SCHEMA_MIGRATIONS (version INTEGER PRIMARY KEY, aplicado_en INTEGER)` y scripts incrementales idempotentes.

[⬆ Volver al Índice](#indice)

---

<a id="bloque-3"></a>
## 4. ⚙️ Bloque 3: Backend FastAPI (Rendimiento, Observabilidad y Arquitectura)

### `MEJ-08` (🟠 P1 Alto) — Reducir round-trips WAN a SQLite Cloud y optimizar KPIs SQL
* **Archivos afectados:**
  * [`backend/app/routers/comercial_admin.py`](../../backend/app/routers/comercial_admin.py#L237-L268) (y líneas 312–370)
  * [`backend/app/security.py`](../../backend/app/security.py#L65-L68)
  * [`backend/app/routers/campo_ops.py`](../../backend/app/routers/campo_ops.py#L571-L602)
* **Problema:**
  * `obtener_resumen_ejecutivo_admin` ejecuta **8 consultas secuenciales** a SQLite Cloud y llama a `resumen_y_libro_financiero`, que descarga **todas las filas históricas de `TRANSACCIONES_FINANCIERAS`** solo para sumar ingresos y egresos en Python.
  * `get_current_user` consulta `USUARIOS` en SQLite Cloud en **cada petición HTTP autenticada**, duplicando la latencia de red en endpoints simples.
  * No existe soporte para descarga incremental (**delta-sync** mediante `?since=`) en el padrón ni en los listados.
* **Solución técnica:**
  1. Calcular los KPIs financieros directamente en SQLite Cloud con una sola consulta agregada:
     ```sql
     SELECT
       COALESCE(SUM(CASE WHEN tipo_movimiento = 'Ingreso' THEN monto ELSE 0 END), 0) AS ingresos,
       COALESCE(SUM(CASE WHEN tipo_movimiento = 'Egreso'  THEN monto ELSE 0 END), 0) AS egresos
     FROM TRANSACCIONES_FINANCIERAS;
     ```
  2. Añadir un caché en memoria con TTL corto (15–30 s) en `get_current_user` para validar estado `activo`, invalidándolo de inmediato en los endpoints de edición o suspensión de usuarios.
  3. Incorporar parámetro opcional `?since=<epoch_ms>` en `/api/v1/campo/padron-activo` y listados históricos para transferir únicamente registros modificados desde la última sincronización.

### `MEJ-09` (🟠 P1 Alto) — Ciclo de vida (`lifespan`), `/health` resiliente, exception handlers y logging
* **Archivos afectados:**
  * [`backend/app/main.py`](../../backend/app/main.py#L41-L53)
  * [`backend/app/database.py`](../../backend/app/database.py#L47-L60)
* **Problema:**
  * `FastAPI` no define `lifespan` para inicializar el pool en el arranque ni cerrar ordenadamente las conexiones a SQLite Cloud al apagar el servidor.
  * `/api/v1/health` hardcodea `"base_datos": "fincacontrol.sqlite"` en lugar de mostrar `SQLITECLOUD_DB` real, y si SQLite Cloud está inaccesible lanza una excepción sin capturar (`HTTP 500`).
  * Existen bloques `except Exception: pass` sin registro de logs para diagnosticar fallos en producción.
* **Solución técnica:**
  1. Definir `@asynccontextmanager async def lifespan(app: FastAPI)` para precalentar y cerrar el pool de SQLite Cloud.
  2. Envolver `/api/v1/health` en `try/except` devolviendo `HTTP 503 Service Unavailable` con detalle controlado cuando falle el clúster, usando la variable real de configuración de BD.
  3. Registrar un `@app.exception_handler` global en `main.py` para mapear errores de infraestructura de SQLite Cloud a respuestas JSON limpias (`503`, `409`, `400`).
  4. Configurar `logging` estructurado en todo el backend para auditar reconexiones, latencias altas y errores de sincronización.

### `MEJ-10` (🟡 P2 Medio) — Validación estricta de schemas y separación en Service Layer
* **Archivos afectados:**
  * [`backend/app/schemas.py`](../../backend/app/schemas.py)
  * [`backend/app/routers/*.py`](../../backend/app/routers/)
* **Problema:**
  * Los campos de fecha (`fecha_hora`, `fecha_pesaje`, `fecha_aplicacion`, `fecha_evento`, `fecha_despacho`) son `str` libres sin validación de formato en Pydantic, pudiendo llegar hasta `_parse_iso_date(...)` y provocar `ValueError` (`500 Internal Server Error`).
  * Los endpoints de listado aceptan `limit: int = 50` sin cota máxima ni validación `ge=1` (alguien podría pedir `limit=1000000` o `-1`).
  * Toda la lógica de negocio (cálculo de GDP, reglas de preñez, fechas de parto/secado, retiros sanitarios) vive mezclada con SQL dentro de los archivos de routers.
* **Solución técnica:**
  1. Usar tipos `date`/`datetime` o validadores Pydantic para fechas ISO, y `Query(default=50, ge=1, le=200)` en todos los parámetros de paginación.
  2. Extraer las reglas zootécnicas y de negocio hacia una capa `backend/app/services/` para desacoplar los controladores HTTP de la lógica de dominio y facilitar pruebas unitarias.

[⬆ Volver al Índice](#indice)

---

<a id="bloque-4"></a>
## 5. 📱 Bloque 4: Frontend Flutter (Rendimiento, Refactorización y Módulos Pendientes)

### `MEJ-11` (🟠 P1 Alto) — Reemplazar polling agresivo de 20 s por sincronización inteligente
* **Archivo afectado:** [`fincacontrol_app/lib/ui/view_models/app_view_model.dart`](../../fincacontrol_app/lib/ui/view_models/app_view_model.dart#L84-L90) (y líneas 142–220)
* **Problema:**
  * `Timer.periodic` cada 20 segundos llama a `verificarYSincronizarEnSegundoPlano()`, lo que dispara `health` + hasta **10 peticiones GET secuenciales completas** (`configuracion`, `razas`, `padron`, `sanidad`, `ordenos`, `pesajes`, `reproduccion`, `resumen`, `usuarios`, `ventas_canal`, `ventas_leche`) aunque no haya ningún dato nuevo.
  * Esto consume batería y megabytes de datos móviles en fincas rurales con cobertura intermitente, además de provocar reconstrucciones innecesarias en la UI cada 20 segundos.
* **Solución técnica:**
  1. Integrar `connectivity_plus` junto con el ciclo de vida de la app (`AppLifecycleState.resumed`) para disparar sincronización cuando vuelva la red o al volver a primer plano, ampliando el intervalo de respaldo pasivo.
  2. Paralelizar las descargas iniciales independientes mediante `Future.wait([...])`.
  3. Consumir delta-sync (`?since=`) cuando se conecte y disparar `notifyListeners()` únicamente si hubo cambios efectivos en datos o conectividad.

### `MEJ-12` (🟠 P1 Alto) — Implementar vistas Flutter del Módulo de Finanzas y Auditoría
* **Archivos afectados:**
  * [`fincacontrol_app/lib/ui/views/app_shell_screen.dart`](../../fincacontrol_app/lib/ui/views/app_shell_screen.dart#L26-L35) (y líneas 589–597)
  * [`fincacontrol_app/lib/data/services/api_service.dart`](../../fincacontrol_app/lib/data/services/api_service.dart)
* **Problema:** En el panel lateral del Administrador, la opción **`💰 Caja, Costos y Auditoría`** muestra únicamente un `SnackBar` de "próximo módulo (Sprint 5)", a pesar de que el backend ya expone `/api/v1/finanzas` (`GET/POST`) y `/api/v1/admin/historial` (`GET`).
* **Solución técnica:**
  1. Agregar los métodos `obtenerFinanzas()`, `registrarTransaccionFinanciera(...)` y `consultarHistorialAcciones(...)` en `ApiService`.
  2. Implementar los modelos correspondientes en `app_models.dart` y el caché de lectura rápida en `LocalSqliteService`.
  3. Crear las pantallas operativas exclusivas del `ADMINISTRADOR`:
     * **Caja y Costos:** KPIs de ingresos, egresos, utilidad neta, costo directo por litro ($\text{\$/L}$) y registro de egresos operacionales.
     * **Historial de Acciones:** visor inmutable filtrable por rol (`ADMINISTRADOR`/`OPERADOR`), módulo, origen (`ONLINE_DIRECTO` / `OFFLINE_SINCRONIZADO`) y buscador textual.

### `MEJ-13` (🟡 P2 Medio) — Refactorizar *God Classes* (`FincaRepository` y `AppViewModel`)
* **Archivos afectados:**
  * [`fincacontrol_app/lib/data/repositories/finca_repository.dart`](../../fincacontrol_app/lib/data/repositories/finca_repository.dart) (**1,947 líneas**)
  * [`fincacontrol_app/lib/ui/view_models/app_view_model.dart`](../../fincacontrol_app/lib/ui/view_models/app_view_model.dart) (**830 líneas**)
* **Problema:** Toda la lógica de autenticación, censo, leche, carne, sanidad, reproducción, usuarios y sincronización reside en dos archivos gigantes, y un solo `ChangeNotifier` reconstruye vistas ajenas cuando cambia un estado menor.
* **Solución técnica:**
  1. Segmentar `FincaRepository` por dominio: `AuthRepository`, `GanadoRepository`, `CampoSyncRepository`, `ComercialFinanzasRepository`.
  2. Dividir `AppViewModel` en controladores acotados por flujo o módulo (o mediante `Provider` / `Riverpod` manteniendo la capa `ui/view_models/`), reduciendo acoplamiento y facilitando pruebas unitarias.

### `MEJ-14` (🟡 P2 Medio) — Optimización de SQLite local en Android (`sqflite`)
* **Archivo afectado:** [`fincacontrol_app/lib/data/services/local_sqlite_service.dart`](../../fincacontrol_app/lib/data/services/local_sqlite_service.dart#L99-L119)
* **Problema:**
  * `guardarPadronActivo` borra toda la tabla y ejecuta un `await txn.insert(...)` por cada animal dentro de un bucle `for`, lo cual genera cientos de llamadas por el Platform Channel cuando el hato supera las 300–500 reses.
  * `cache_referencia_resumen` almacena historiales enteros como un único string JSON, obligando a reserializar toda la lista en cada inserción.
* **Solución técnica:**
  1. Utilizar `final batch = txn.batch(); ... await batch.commit(noResult: true);` dentro de `guardarPadronActivo`.
  2. Acotar el tamaño de los historiales cacheados en `cache_referencia_resumen` (o migrar historiales frecuentes a tablas indexadas si crecen) y habilitar `PRAGMA journal_mode = WAL;` en la base local móvil.

[⬆ Volver al Índice](#indice)

---

<a id="bloque-5"></a>
## 6. 🧪 Bloque 5: Pruebas Automatizadas, Calidad y Despliegue

### `MEJ-15` (🟡 P2 Medio) — Suite `pytest` aislada para el Backend
* **Archivo actual:** [`backend/test_api_live.py`](../../backend/test_api_live.py)
* **Problema:** Solo existe un script secuencial manual que escribe directamente contra SQLite Cloud en vivo; no hay suite automática reproducible sin afectar datos reales ni pruebas de fallos/concurrencia.
* **Solución técnica:**
  1. Crear `backend/tests/` con `pytest`, usando una base SQLite temporal aislada por test (aprovechando la paridad dialectal 100% con SQLite Cloud).
  2. Cubrir casos críticos: intento de secuestro de `bootstrap-inicial`, rollback tras fallo a mitad de una venta/parto, prevención de sobreventa concurrente de leche, bloqueo sanitario en canal (`422`) y autorización RBAC (`401`/`403`).

### `MEJ-16` (🔵 P3 Evolutivo) — Integración Continua (CI) y ampliación de tests Flutter
* **Archivo actual:** [`fincacontrol_app/test/widget_test.dart`](../../fincacontrol_app/test/widget_test.dart)
* **Problema:** Las pruebas actuales validan muy bien la lógica local (`usarMemoria: true`), pero no prueban la capa HTTP (`ApiService` con `MockClient`) ni la reconciliación real tras sincronizar una cola con conflictos de aretes o errores `409`. Tampoco hay pipeline automático en GitHub.
* **Solución técnica:**
  1. Añadir tests unitarios para `ApiService` y escenarios de error/reintento de `sincronizarColaFifo()`, además de widget tests para Finanzas y Auditoría.
  2. Crear `.github/workflows/ci.yml` que ejecute en cada push/PR: `pytest` (backend), `flutter analyze` y `flutter test` (frontend).

### `MEJ-17` (🔵 P3 Evolutivo) — Preparación para Despliegue Productivo
* **Archivos nuevos sugeridos:** `backend/Dockerfile`, configuración de entorno productivo.
* **Problema:** El backend actualmente se ejecuta localmente con `uvicorn --reload` sobre HTTP plano en LAN/emulador (`10.0.2.2:8000`).
* **Solución técnica:**
  1. Crear `Dockerfile` liviano (`python:3.12-slim`) con `uvicorn` (o `gunicorn` + `uvicorn.workers.UvicornWorker` una vez implementado el pool).
  2. Desplegar detrás de HTTPS/TLS obligatorio (Railway, Render, Fly.io o VPS con Nginx/Caddy) para proteger los JWTs y credenciales en tránsito.
  3. Añadir *rate limiting* (ej. `slowapi`) sobre `/api/v1/auth/login` para mitigar ataques de fuerza bruta sobre PINes de 4 dígitos.
  4. Documentar política de backups automáticos y rotación de `apikey` en el panel de **SQLite Cloud**.

[⬆ Volver al Índice](#indice)

---

<a id="hoja-ruta"></a>
## 7. 🗓️ Hoja de Ruta Recomendada y Checklist de Seguimiento

### Hoja de Ruta por Fases

| Fase | Foco Principal | Mejoras Incluidas | Impacto Esperado |
| :--- | :--- | :--- | :--- |
| **Fase 1 (Inmediata — P0)** | Seguridad y Atomicidad de Datos | `MEJ-01`, `MEJ-02`, `MEJ-04`, `MEJ-05` | Cierra brechas de autenticación, elimina credenciales en texto plano y garantiza cero registros corruptos o dobles ventas. |
| **Fase 2 (Estabilidad — P1)** | Concurrencia, Red y Finanzas UI | `MEJ-03`, `MEJ-06`, `MEJ-08`, `MEJ-09`, `MEJ-11`, `MEJ-12` | Multiplica concurrencia en FastAPI, reduce latencia WAN y batería móvil, y completa las pantallas de Finanzas y Auditoría. |
| **Fase 3 (Calidad — P2/P3)** | Refactorización, QA y Producción | `MEJ-07`, `MEJ-10`, `MEJ-13`, `MEJ-14`, `MEJ-15`, `MEJ-16`, `MEJ-17` | Código modular y testeable, migraciones controladas, CI en GitHub y despliegue HTTPS productivo. |

### Checklist de Ejecución

#### ⚙️ Backend & SQLite Cloud
- [x] **`MEJ-01`:** Bloquear `POST /api/v1/auth/bootstrap-inicial` cuando ya exista un administrador activo (`HTTP 403`).
- [x] **`MEJ-04`:** Implementar `with transaction() as conn:` (`BEGIN IMMEDIATE / COMMIT / ROLLBACK`) y aplicarlo en ventas, partos, sanidad, ordeño, pesaje, usuarios y bootstrap.
- [x] **`MEJ-05`:** Mover validaciones previas dentro de la transacción de escritura (eliminar TOCTOU) y devolver `409 Conflict` / idempotencia limpia.
- [x] **`MEJ-06`:** Reemplazar `_RAW_CONN` + `_DB_LOCK` por pool acotado de conexiones (`LifoQueue`) con `__enter__`/`__exit__`, timeouts y reintentos solo en lecturas `SELECT`.
- [x] **`MEJ-03`:** Validar `JWT_SECRET` obligatorio en producción (`APP_ENV=production`), parametrizar `CORS` y validar `db_name` por regex.
- [x] **`MEJ-08`:** Calcular KPIs financieros en SQL (`SUM(CASE WHEN ...)`) y agregar caché TTL en `get_current_user` (con invalidación inmediata) + delta-sync (`?since=`).
- [x] **`MEJ-09`:** Añadir `lifespan`, `/api/v1/health` resiliente (`503`), `@app.exception_handler` global y `logging` estructurado.
- [x] **`MEJ-07` & `MEJ-10`:** Usar `fetchone()` en `fetch_one`, validar fechas ISO (`IsoDateStr`) y límites `Query(ge=1, le=200)` en Pydantic/routers *(extracción opcional de `services/` y migraciones incrementales reservadas para evolución v2)*.

#### 📱 Frontend Flutter
- [x] **`MEJ-02`:** Migrar JWT y Refresh Token a `flutter_secure_storage` (`SecureTokenStore`), eliminar `_kSyncCred` en texto plano y fortalecer hash offline con `PBKDF2-HMAC-SHA256` + salt aleatorio.
- [x] **`MEJ-11`:** Sustituir polling agresivo de 20 s por ciclo de vida (`AppLifecycleState.resumed`), respaldo pasivo de 2 min y descargas paralelas con `Future.wait`.
- [x] **`MEJ-12`:** Construir las pantallas de **Caja y Costos (`$/L`)** (`/api/v1/finanzas`) y **Historial de Auditoría Inmutable** (`/api/v1/admin/historial`) exclusivas del Administrador.
- [x] **`MEJ-14`:** Optimizar `LocalSqliteService` con `txn.batch()` en `guardarPadronActivo` y `PRAGMA journal_mode = WAL` *(modularización `MEJ-13` reservada para evolución v2)*.

#### 🧪 QA & DevOps
- [x] **`MEJ-15`:** Crear suite aislada con `pytest` en `backend/tests/` (6/6 pruebas aprobadas sobre SQLite temporal).
- [x] **`MEJ-16` & `MEJ-17`:** Ampliar tests HTTP con `MockClient` en Flutter (9/9 pruebas aprobadas), configurar CI en `.github/workflows/ci.yml` y desplegar API HTTPS en **Render** (`https://fincacontrol.onrender.com`).

[⬆ Volver al Índice](#indice)
