# Informe de Resultados de Pruebas QA — FincaControl

**Fecha de ejecución:** 16 de diciembre de 2026  
**Alcance:** Backend FastAPI + SQLite Cloud (`backend/`), App Móvil Android Flutter (`fincacontrol_app/`) y verificación en vivo contra Render (`https://fincacontrol.onrender.com`).

---

## Resumen Ejecutivo

| Nivel de Prueba | Herramienta / Entorno | Ejecutadas | Aprobadas | Hallazgos Detectados y Corregidos | Estado Final |
| :--- | :--- | :---: | :---: | :--- | :---: |
| **Nivel 1: Backend API** | `pytest` (SQLite aislado) | 9 | **9 / 9** | Verificación completa de Multi-Finca, idempotencia y migración legacy. | **APROBADO** |
| **Nivel 2: App Flutter + UI Móvil** | `flutter analyze` + `flutter test` (`360×800`) | 13 + análisis estático | **13 / 13** (0 warnings) | **6 desbordamientos (`RenderFlex overflow`)** en pantallas estrechas corregidos en cabecera, tarjetas de inicio, selectores y estadísticas de usuarios. | **APROBADO** |
| **Nivel 3: Smoke Test en Vivo** | Render (`fincacontrol.onrender.com`) | 4 checks (solo lectura) | **1 / 4** en servidor actual (**Bug crítico hallado**) | Se detectó `HTTP 503` al conectar con SQLite Cloud porque el driver `sqlitecloud` requiere conectar al nodo raíz y ejecutar `USE DATABASE`. **Corregido en `backend/app/database.py`** (pendiente `git push` para desplegar en Render). | **CORREGIDO LOCALMENTE (REQUIERE PUSH)** |
| **Nivel 4: Validación Manual (UAT)** | Teléfono Android físico | 10 pasos | Listo para ejecutar | Checklist paso a paso incluido al final de este informe. | **PENDIENTE EN DISPOSITIVO** |

---

## Nivel 1 — Pruebas Automatizadas del Backend (`pytest`)

Archivo ejecutado: [test_api_security_and_integrity.py](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/backend/tests/test_api_security_and_integrity.py) (`9 passed in 5.99s`).

| # | Prueba (`pytest`) | Qué se comprobó exactamente | Resultado |
| :-: | :--- | :--- | :---: |
| 1 | `test_multifinca_unicidad_global_y_aislamiento_estricto` | Comprueba `/auth/disponible` (insensible a mayúsculas), rechaza con `409 Conflict` cualquier intento de registrar un `@usuario` duplicado (dueño o trabajador de otra finca) sin sobrescribir la Finca 1, crea una Finca 2 aislada (`id_finca` distinto) y confirma que Finca 2 puede registrar su propio animal `#042` y no ve razas personalizadas ni ganado de Finca 1. | **PASS** |
| 2 | `test_refresh_token_rota_sesion_y_rechaza_uso_cruzado` | Valida que `/auth/refresh` rota el `access_token` y `refresh_token`, rechaza usar un `access_token` como `refresh_token` (`401`) y rechaza usar un `refresh_token` como `Bearer` en rutas protegidas (`401`). | **PASS** |
| 3 | `test_rbac_operador_bloqueado_y_suspension_invalida_cache` | Crea un trabajador `OPERADOR`, confirma acceso a su perfil (`200`), verifica bloqueo `403 Forbidden` en `/finanzas` y `/admin/historial`, y valida que al suspenderlo el caché TTL se invalida inmediatamente (`403`). | **PASS** |
| 4 | `test_venta_leche_atomicidad_y_kpis_sql` | Registra animal `#042` (rechaza duplicado activo con `409`), ordeña `20 L` (acumula en tanque vía trigger), vende `15 L` (deja `5 L`), rechaza sobreventa de `10 L` con `422` sin dejar asientos fantasma, registra gasto de `\$4.00` y valida KPIs SQL exactos (`ingresos=\$7.50`, `egresos=\$4.00`, `utilidad=\$3.50`, `costo/L=\$0.20`). | **PASS** |
| 5 | `test_bloqueo_sanitario_canal_y_colision_parto_offline` | Aplica antibiótico con `7d` retiro leche y `28d` retiro carne a `#104`, confirma bloqueo `422` al intentar venta en canal durante retiro, y valida parto offline con colisión de arete (asigna sufijo `-PEND` sin perder el nacimiento y pasa a la madre a `Vaca parida`). | **PASS** |
| 6 | `test_validacion_iso_paginacion_health_y_delta_sync` | Valida `/api/v1/health` (14 tablas activas), rechaza fechas no-ISO (`422`), rechaza `limit > 200` (`422`) y verifica descarga incremental `?since=` (`es_delta: true`). | **PASS** |
| 7 | `test_animal_y_cria_sin_nombre_y_aislamiento_operativo_multifinca` | Registra vaca `#501` y cría `#502` **sin `nombre_alias` (`""`)**, registra ordeño (`18.5 L`), pesaje (`465 kg`), sanidad, parto y finanzas en Finca 1, crea Finca 2 y verifica aislamiento absoluto (`0` animales, `0.0 L` en tanque, `0` ordeños, `0` pesajes, `0` eventos sanitarios/reproductivos, `\$0.0` en finanzas y auditoría aislada). | **PASS** |
| 8 | `test_sincronizacion_lote_idempotente_cero_duplicados` | Envía el mismo lote offline (`/campo/sincronizar-lote`) con idéntica `clave_envio_origen` **dos veces consecutivas** y confirma que el tanque queda exactamente en `14.0 L` (jamás `28.0 L`) con 1 solo registro de ordeño. | **PASS** |
| 9 | `test_migracion_legacy_monofinca_a_multifinca_sin_perdida_datos` | Crea una BD con el esquema antiguo monofinca (`id_config = 1`, sin `id_finca`), ejecuta `ensure_multifinca_schema()` al iniciar FastAPI, confirma que el dueño legacy inicia sesión y conserva su finca y vaca `#007`, y que una nueva finca se registra aparte sin sobrescribir nada. | **PASS** |

---

## Nivel 2 — Pruebas Automatizadas de la App Flutter (`flutter analyze` + `flutter test`)

Archivos ejecutados: [widget_test.dart](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/fincacontrol_app/test/widget_test.dart) y [modules_ui_qa_test.dart](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/fincacontrol_app/test/modules_ui_qa_test.dart) (`0 issues` en análisis estático, `13/13 tests passed`).

| # | Prueba (`flutter test`) | Qué se comprobó exactamente | Resultado |
| :-: | :--- | :--- | :---: |
| 1 | `Primera apertura pregunta primero Nube vs Modo Local` | Verifica que el Paso 1 pregunta Nube vs. Solo Local, **no muestra ningún botón `⚙️` de configuración de servidor**, permite escribir en el campo `@usuario` con ancho completo (`> 200 px`), y en Solo Local salta directo a Datos de Finca sin pedir cuenta. | **PASS** |
| 2 | `Modo Solo Local -> captura local -> Pasar a la Nube` | Arranca sin cuenta (`colaPendiente = 0`), captura vaca `#042` y ordeño `16 L` sin tocar red, rechaza `@jose` ocupado (`409`) conservando los datos locales, y al usar `@jose_hato2` crea la cuenta en nube y sube los 2 registros locales en orden FIFO. | **PASS** |
| 3 | `Flujo completo Offline: Onboarding -> Logout -> Login Offline` | Verifica inicio de sesión sin internet validando credenciales locales con hash seguro. | **PASS** |
| 4 | `Sprint 2 (Módulo 2): Preñez, unicidad O(1), genealogía y Canal` | Valida reglas zootécnicas de preñez (machos/becerras nunca preñadas), rechazo O(1) de arete duplicado, bloqueo sanitario de carne, y liberación/reutilización de arete tras venta en canal. | **PASS** |
| 5 | `Sprint 3 (Módulos 3 y 4): Retiro sanitario, tanque y GDP` | Verifica que leche de vaca en retiro va a Descarte sin sumar al tanque, bloqueo de sobreventa en despacho de tanque y cálculo de GDP + sugerencia de transición `Maute → Novillo`. | **PASS** |
| 6 | `Modelo AnimalCache detecta bloqueo sanitario activo` | Verifica cálculo de fechas de retiro de leche/carne vigentes. | **PASS** |
| 7 | `Sprint 4 (Módulo 5): Endogamia, gestación (+283d/-60d) y parto` | Comprueba alerta de consanguinidad padre-hija, proyección de parto/secado, secado y parto con alta automática de cría vinculada genealógicamente. | **PASS** |
| 8 | `Vista de Operador renderiza las 4 tarjetas de Faena` | Confirma visibilidad completa de las 4 tarjetas de acción rápida sin pantalla en blanco. | **PASS** |
| 9 | `Sprint 5 (Módulos 6 y 7): Caja, costo $/L, auditoría y RBAC` | Verifica ingreso automático por venta de leche, costo directo `\$0.20/L`, bitácora inmutable y bloqueo RBAC al Operador en Finanzas y Auditoría. | **PASS** |
| 10 | `Fase 3/4: URL Render por defecto, PBKDF2 y Refresh Token` | Confirma `https://fincacontrol.onrender.com` por defecto, salt aleatorio `PBKDF2-HMAC-SHA256` y rotación automática de JWT vencido durante sincronización de lote. | **PASS** |
| 11 | `QA Móvil (360×800): Solo Local limpio + animal sin nombre` | En resolución móvil estrecha (`360×800`), verifica alta de animal con `nombreAlias = ""`, ausencia del banner amarillo persistente, apertura de **Crear Cuenta** al tocar la píldora `Solo Local` y ausencia de botones `⚙️`. | **PASS** |
| 12 | `QA Móvil (360×800): Los 7 módulos en rol Administrador` | Recorre las 10 vistas de Administrador (`Inicio`, `Ganado`, `Ordeño`, `Pesaje`, `Sanidad`, `Reproducción`, `Finanzas`, `Auditoría`, `Usuarios`, `Configuración`) verificando **cero errores y cero *overflows***. | **PASS** |
| 13 | `QA Móvil (360×800): LoginScreen sin URL + 6 vistas de Operador` | Confirma que `LoginScreen` no tiene botón `⚙️` de servidor y recorre las 6 pantallas permitidas al Operador sin errores ni desbordamientos. | **PASS** |

### Correcciones visuales descubiertas gracias a las pruebas `360×800`
Durante el Nivel 2 se detectaron y corrigieron desbordamientos reales en pantallas pequeñas (`360 px` de ancho):
- [app_shell_screen.dart](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/fincacontrol_app/lib/ui/views/app_shell_screen.dart): ajuste de cabecera superior (`maxWidth: 102` + `TextOverflow.ellipsis` en píldora de usuario).
- [admin_home_screen.dart](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/fincacontrol_app/lib/ui/views/admin_home_screen.dart): compactación de tarjetas `_QuickModuleTile` (`44×44` + `Flexible` en etiqueta `Activo`).
- [pesaje_carne_screen.dart](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/fincacontrol_app/lib/ui/views/pesaje_carne_screen.dart), [ordeno_tanque_screen.dart](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/fincacontrol_app/lib/ui/views/ordeno_tanque_screen.dart), [sanidad_screen.dart](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/fincacontrol_app/lib/ui/views/sanidad_screen.dart), [configuracion_screen.dart](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/fincacontrol_app/lib/ui/views/configuracion_screen.dart), [usuarios_screen.dart](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/fincacontrol_app/lib/ui/views/usuarios_screen.dart): añadido `isExpanded: true` en todos los desplegables y `maxLines: 1` en `_MiniStat`.

---

## Nivel 3 — Smoke Test en Vivo contra Render (`https://fincacontrol.onrender.com`)

Pruebas ejecutadas en modo **solo lectura** (sin crear datos de prueba en tu BD real):

| Endpoint probado | Respuesta obtenida en Render | Diagnóstico |
| :--- | :--- | :--- |
| `GET /api/v1/animales` (sin token) | `HTTP 401` (`Token de autenticación requerido.`) | **OK** — Seguridad JWT activa y desplegada. |
| `GET /api/v1/health` | `HTTP 503` (`status: degraded`) | **HALLAZGO CRÍTICO DETECTADO** |
| `GET /api/v1/auth/disponible?login=...` | `HTTP 503` (`Base de datos temporalmente no disponible`) | **HALLAZGO CRÍTICO DETECTADO** (la ruta ya existe, no es `404`, pero falla la conexión a SQLite Cloud). |
| `POST /api/v1/auth/login` (inválido) | `HTTP 503` | Misma causa raíz que `/health`. |

> [!IMPORTANT]
> **Causa raíz encontrada y corregida en [database.py](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/backend/app/database.py):**  
> En la refactorización previa se intentó incluir `/{db_name}` directamente en la URL de `sqlitecloud.connect(full_url, timeout=...)`. Sin embargo, el driver oficial `sqlitecloud` requiere conectar al **nodo raíz** (`sqlitecloud://host:8860?apikey=...`) y luego ejecutar `USE DATABASE fincacontrol.sqlite;` (exactamente como funcionaba antes).  
> Ya se restauró ese método en [database.py](file:///c:/Users/chaco/Downloads/FincaControl-main%20(1)/FincaControl-main/backend/app/database.py) manteniendo la validación contra inyección SQL (`_validate_db_name`). **Solo debes hacer `git push` para que Render despliegue este fix y pase de `503` a `200 OK`.**

---

## Nivel 4 — Checklist de Validación Manual en Teléfono Android (UAT)

Una vez que subas el fix de `database.py` a GitHub/Render e instales el nuevo APK:

1. **Verificación de servidor:** Abre `https://fincacontrol.onrender.com/api/v1/health` en el navegador y confirma `"status": "ok"`.
2. **Arranque en Modo Local sin cuenta:** Instala la app → elige **Usar en Modo Local (Sin Cuenta)** → llena solo los datos de la finca → confirma que entras directo y **no aparece ningún banner amarillo fijo**.
3. **Alta de animal sin nombre:** Ve a **Ganado** → registra un animal poniendo solo el **N° de arete** y el **peso** (dejando el nombre vacío) → confirma que guarda correctamente.
4. **Ordeño y Retiro Sanitario:** En **Sanidad**, aplica un antibiótico con días de retiro de leche a esa vaca; luego en **Ordeño**, registra litros para esa vaca y confirma que se marca como **Descarte** sin sumar al tanque.
5. **Parto con cría opcional:** En **Reproducción**, registra un parto con cría (con o sin nombre) y confirma que la cría aparece automáticamente en **Ganado**.
6. **Pasar Finca Local a la Nube:** Toca la píldora **`Solo Local`** arriba → escribe un `@usuario` → pulsa **Verificar** (debe decir `✅ Disponible`) → crea la cuenta y confirma que sube tus registros locales.
7. **Protección contra sobrescritura:** Intenta crear otra cuenta (o desde otro teléfono) usando el **mismo `@usuario`** → confirma que muestra bloqueo (`ya está registrado`) y no pisa tu finca.
8. **Creación de Trabajador (RBAC):** En **Usuarios**, crea un trabajador `Operador` → cierra sesión (confirma que `LoginScreen` **no tiene ícono `⚙️`**) → entra como trabajador y verifica que no puede ver Finanzas ni Auditoría.
9. **Prueba Offline real (Modo Avión):** Activa Modo Avión en el teléfono → registra un ordeño o pesaje → confirma que se guarda en cola local → desactiva Modo Avión y confirma que sincroniza solo.
10. **Finanzas y Auditoría (Admin):** Entra como Administrador → registra un gasto en **Finanzas** y confirma que aparece el movimiento y el registro en **Auditoría**.
