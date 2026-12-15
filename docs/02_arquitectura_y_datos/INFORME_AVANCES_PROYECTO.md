# 📑 Informe Consolidado de Últimos Avances y Guía de Compilación y Pruebas — FincaControl

> **Proyecto:** FincaControl — Sistema Integral de Gestión Ganadera de Doble Propósito (Leche y Carne)  
> **Autores (Grupo 3):** Johan Maldonado – José Chacón  
> **Fecha de Corte:** Diciembre de 2026  
> **Estado General:** **100% del MVP Completado y Endurecido para Producción** — Base de Datos `SQLite Cloud` (14 tablas + 3 triggers), API REST `FastAPI /api/v1` desplegada en **Render** (`https://fincacontrol.onrender.com`), Aplicación Móvil Android (`Flutter`) con los **7 módulos completos (Sprints 1–5)**, almacenamiento seguro de tokens (`flutter_secure_storage` + `PBKDF2`), **15 pruebas automatizadas** (`6 pytest` + `9 Flutter`) y APK de producción (`app-release.apk`) compilado.

---

## 1. 🎯 Propósito del Informe

Este documento consolida el avance técnico alcanzado en la transición de **FincaControl** desde la etapa de validación de diseño hacia su construcción real en software funcional, abarcando cuatro hitos consecutivos:

1. **Corrección del prototipo interactivo y redefinición UX móvil** con base en los resultados obtenidos en los formularios de evaluación de usabilidad.
2. **Especificación Técnica de Datos** (modelo relacional, restricciones de integridad, estructuras de datos en memoria y complejidad algorítmica).
3. **Modelado UML físico para SQLite Cloud** (`14` tablas centrales, índice condicional y `3` *triggers* transaccionales).
4. **Levantamiento en vivo de la Base de Datos y API REST (`/api/v1`), junto con la integración inicial del Frontend Android en Flutter** (arquitectura *Local-First* con sincronización automática a la nube).

Al final del documento se incluye un **manual reproducible paso a paso** para que cualquier integrante, docente o evaluador pueda instalar dependencias, levantar el servidor, compilar el APK de Android y probar todo el sistema de extremo a extremo.

---

## 2. 🎨 Hito 1: Corrección del Prototipo en Base a los Formularios de Evaluación

Tras aplicar el instrumento de evaluación cruzada (*Prototipo + Guía de Usuario*) a **$N = 7$ evaluadores** ($42$ ejecuciones prácticas de tareas y $126$ mediciones en escala Likert, documentadas en [`INFORME_RESULTADOS_EVALUACION_USABILIDAD.md`](../04_validacion_usabilidad/INFORME_RESULTADOS_EVALUACION_USABILIDAD.md)), el proyecto obtuvo **$100\%$ de dictámenes aprobatorios** y una media global de **$4.13 / 5.00$ ($82.5\%$)**.

Las observaciones de los evaluadores permitieron detectar fricciones específicas en pantallas pequeñas de teléfono que fueron corregidas tanto en el prototipo ([`prototipo/index.html`](../../prototipo/index.html)) como en el diseño de la app Android real:

| Hallazgo en los Formularios de Evaluación | Corrección Aplicada en Prototipo y Diseño Móvil |
| :--- | :--- |
| **Barra horizontal de 10 pestañas cortada en móviles pequeños** (`D3.2`: media $3.14/5.00$). | Se reemplazó la tira saturada de pestañas por navegación nativa Android: **Menú Lateral Izquierdo (`☰ Drawer`)** + **Barra Inferior (`BottomNavigationBar`)** adaptada a cada rol. |
| **Exceso de texto explicativo en pantalla** (banners didácticos que restaban espacio operativo). | Se aplicó el **Principio de Interfaz Limpia en Uso Real**: se eliminaron los bloques extensos y el banner superior de despacho en el inicio administrativo, abriendo directamente con **`📊 Estado Actual de la Finca`**. |
| **Cambio artificial de rol mediante un botón superior** (`Tarea 5`: $42.9\%$ con dificultad inicial). | Se incorporó formalmente la **Pantalla de Inicio de Sesión obligatoria** y el módulo **Usuarios y Roles (`HU-21`)** con control de permisos `RBAC` (`ADMINISTRADOR` vs. `OPERADOR`). |
| **Rigidez en los puestos de trabajo del personal de campo.** | El campo **Cargo en la Finca** pasó a ser **texto libre personalizable** acompañado de chips rápidos de sugerencia (*Ordeñador*, *Corralero*, *Veterinario*, *Caporal*, etc.). |
| **Sobrecarga al mezclar formularios de registro con tablas históricas.** | Se desacoplaron las vistas internas en pestañas separadas (*Registrar* vs. *Historial*) y se ajustaron cuadrículas responsivas (`2×2` en teléfono / `4` columnas en tablet) con botones táctiles ergonómicos ($\ge 48\text{ px}$). |

---

## 3. 📐 Hito 2: Especificación Técnica de Datos

En [`ESPECIFICACION_TECNICA_DATOS.md`](./ESPECIFICACION_TECNICA_DATOS.md) se formalizó la ingeniería de datos tanto en almacenamiento persistente como en memoria RAM del cliente móvil:

* **Arquitectura de Persistencia Dual:**
  * **Núcleo Central Relacional (Fuente Única de Verdad):** Resguarda la totalidad histórica del censo, producción láctea/cárnica, sanidad, reproducción, ventas comerciales, flujo de caja y bitácora inmutable *append-only*.
  * **SQLite Táctico en el Teléfono Android (`3` tablas ligeras):**
    1. `cache_padron_activo`: Copia indexada de los bovinos activos y sus fechas vigentes de retiro sanitario.
    2. `cache_referencia_resumen`: Almacén clave-valor JSON para configuración de la finca, catálogo de razas, cuentas locales hasheadas (`SHA-256`) y último resumen ejecutivo.
    3. `cola_envios_campo`: Buzón transaccional *Outbox* en orden estricto de llegada (**`FIFO`**) para operaciones realizadas sin internet.
* **Separación entre Identidad Técnica e Identidad Ganadera:**
  * `id_animal` (`UUID v4` inmutable para trazabilidad perpetua) separado de `numero_identificador` (arete/número visual único solo entre animales activos, reutilizable tras venta en matadero) y de `hierro` (marca de propiedad compartida por múltiples reses).
* **Estructuras de Datos en Memoria (Dart / Flutter) y Complejidad Algorítmica:**
  * **`Map<String, AnimalCache>` (Tabla Hash):** Búsqueda instantánea en manga o vaquera por número de animal en tiempo constante **`O(1)`**.
  * **`Set<String>` (Conjunto Hash):** Verificación inmediata de bloqueo sanitario activo (leche/carne en retiro) en **`O(1)`**.
  * **`Queue<OperacionColaCampo>` (Cola `FIFO`):** Encolado y desencolado cronológico de operaciones pendientes en **`O(1)`** por elemento, garantizando que un parto o tratamiento se procese antes que un ordeño posterior.
  * **Grafo Acíclico Dirigido (`DAG`) Genealógico:** Referencias autorreferenciales `id_madre` e `id_padre` para trazabilidad de consanguinidad y crías.

---

## 4. 🏛️ Hito 3: Diagrama UML Físico para SQLite Cloud

En [`DIAGRAMA_UML_SQLITE_CLOUD.md`](./DIAGRAMA_UML_SQLITE_CLOUD.md) se adaptó y expandió el modelo relacional al motor **SQLite Cloud**, definiendo **14 tablas físicas**, restricciones declarativas y automatismos internos de base de datos:

1. **Las 14 Tablas del Esquema Central (`fincacontrol.sqlite`):**
   * *Gobierno y Configuración:* `CONFIGURACION_FINCA`, `USUARIOS`, `CATALOGO_RAZAS`, `HISTORIAL_ACCIONES`.
   * *Inventario y Producción:* `ANIMALES`, `TANQUE_LECHE`, `REGISTROS_ORDENO`, `REGISTROS_PESAJE`.
   * *Sanidad y Reproducción:* `EVENTOS_SANITARIOS`, `ANIMAL_EVENTOS_SANITARIOS` *(tabla puente `N:M` para tratamientos individuales o por lote)*, `EVENTOS_REPRODUCTIVOS`.
   * *Comercialización y Finanzas:* `VENTAS_LECHE`, `VENTAS_CANAL`, `TRANSACCIONES_FINANCIERAS`.
2. **Índice Condicional de Unicidad Activa (`uq_numero_id_activo`):**
   * `CREATE UNIQUE INDEX uq_numero_id_activo ON ANIMALES(numero_identificador) WHERE estado_actual = 'Activo';` — impide duplicar aretes en el rebaño vivo permitiendo conservar el historial de animales ya vendidos.
3. **3 Triggers Nativos Ejecutados en la Nube:**
   * `trg_cloud_acumular_leche_tanque`: Suma automáticamente al tanque cada ordeño apto (`es_descarte = 0`).
   * `trg_cloud_descontar_leche_tanque`: Resta automáticamente del tanque los litros despachados en una venta comercial.
   * `trg_cloud_desincorporar_animal_canal`: Cambia el estado del ejemplar a `'Desincorporado / Canal'` al liquidarlo en matadero, liberando su `numero_identificador`.

---

## 5. 🚀 Hito 4: Infraestructura Activa, API REST (`/api/v1`) e Integración Inicial del Frontend

### 5.1. Base de Datos en Vivo (`SQLite Cloud`) y Backend (`FastAPI`)
* **Despliegue de Esquema (`backend/schema_sqlite_cloud.sql` + `backend/init_db.py`):** Se aprovisionaron las **14 tablas**, índices y **3 triggers** directamente sobre la instancia `fincacontrol.sqlite` en **SQLite Cloud**.
* **Servidor API REST (`backend/app/`):** Construido en **Python + FastAPI**, exponiendo **27 endpoints bajo `/api/v1`** organizados en 4 módulos (`auth_users.py`, `core_finca.py`, `campo_ops.py` y `comercial_admin.py`):
  * Autenticación con `BCrypt` + tokens `JWT`, autorización por rol (`RBAC`) y endpoint `POST /api/v1/auth/bootstrap-inicial` para el alta inicial o diferida del propietario y su finca.
  * Conexión persistente *thread-safe* con reconexión automática ante cortes de red (`database.py`).
  * Idempotencia mediante `clave_envio_origen` (`UUID`) y procesamiento por lotes en `POST /api/v1/campo/sincronizar-lote`.
  * Registro automático de auditoría inmutable en `HISTORIAL_ACCIONES` en cada operación de escritura.

### 5.2. Avance Actual de la Aplicación Móvil Android (`fincacontrol_app/`)
Se construyó la primera iteración funcional de la aplicación Android en **Flutter (Dart 3)** bajo arquitectura limpia en 3 capas (`domain`, `data`, `ui`), verificada con `flutter analyze` (0 errores), pruebas automatizadas (`flutter test`) e instalada en teléfono físico Android:

1. **Asistente de Configuración Inicial estilo Play Store (Primera Apertura):**
   * Al instalar y abrir la app por primera vez, presenta un flujo guiado en **3 pasos** (`onboarding_setup_screen.dart`):
     1. **Creación del Usuario Principal (Propietario/Administrador)** con credenciales propias (más opción discreta para vincular un segundo teléfono a una finca ya existente en la nube).
     2. **Datos Básicos de la Finca** (nombre del hato, hierro oficial, propósito productivo, ubicación, capacidad del tanque y precios de referencia).
     3. **Selección de Modo de Almacenamiento Inicial:** permite escoger entre **Guardar en Local (sin depender de internet)** o **Conectarse a Internet ahora (Base de Datos)**. Una vez completado, este asistente no vuelve a mostrarse en aperturas posteriores.
2. **Operación Autónoma *Local-First* + Auto-Sincronización Transparente:**
   * La app **no depende de tener internet para iniciar sesión ni para trabajar**. Aunque el productor elija *Guardar en Local*, todos los registros quedan respaldados en el SQLite del teléfono y un monitor en segundo plano envía automáticamente todo lo pendiente (`BOOTSTRAP_INICIAL`, ajustes, razas, usuarios y capturas `FIFO`) hacia `SQLite Cloud` en cuanto detecta conexión disponible.
3. **Inicio de Sesión Real sin Perfiles Precargados (`login_screen.dart`):**
   * Pantalla limpia de producción con usuario y contraseña/PIN individuales, validación en línea contra la API o validación **Offline** contra el `hash SHA-256` local cuando no hay cobertura en la finca.
4. **Módulos Operativos Completos (100% del MVP — Sprints 1 al 5):**
   * **Contenedor Android (`app_shell_screen.dart`):** Cabecera con menú lateral `☰`, indicador vivo **En Línea / Modo Local** con contador de pendientes y barra inferior por rol.
   * **Módulo 1 — Inicio Ejecutivo (`admin_home_screen.dart`), Usuarios/Roles (`usuarios_screen.dart`) y Configuración (`configuracion_screen.dart`):** KPIs en vivo, gestión de personal con cargo libre y catálogo de razas.
   * **Módulo 2 — Ganado, Censo y Venta en Canal (`ganado_censo_screen.dart`, `hoja_vida_sheet.dart`):** Inventario vivo con unicidad `O(1)`, reglas zootécnicas de preñez, ficha genealógica digital y liquidación en matadero con liberación automática de arete.
   * **Módulo 3 — Ordeño/Tanque (`ordeno_tanque_screen.dart`) y Carne/Pesaje (`pesaje_carne_screen.dart`):** Captura individual o en planilla de vaquera con descarte automático por retiro, despacho comercial del tanque y pesaje en manga con cálculo de `GDP (kg/día)`.
   * **Módulo 4 — Sanidad y Retiros (`sanidad_screen.dart`):** Tratamientos individuales y por lote con vademécum INSAI y bloqueo sanitario instantáneo en `O(1)`.
   * **Módulo 5 — Reproducción, Secado y Partos (`reproduccion_screen.dart`):** Alertas de consanguinidad/endogamia, proyección automática de parto (`+283 d`) y secado (`-60 d`), y alta automática de cría en partos (online y offline con sufijo `-PEND`).
   * **Módulo 6 — Caja, Costos Directos y Costo `$/L` (`finanzas_screen.dart`):** Flujo de caja operativo, punto de equilibrio lechero frente al precio de referencia, desglose por categoría y libro contable unificado (solo Administrador).
   * **Módulo 7 — Historial Inmutable de Auditoría (`auditoria_screen.dart`):** Bitácora *append-only* filtrable por rol, módulo y conectividad (solo Administrador).
   * **Endurecimiento Productivo y QA (`PLAN_DE_MEJORAS_PROYECTO.md`):** Cierre de `bootstrap-inicial` (`403`), transacciones atómicas `BEGIN IMMEDIATE`, pool de conexiones a `SQLite Cloud`, `Refresh Tokens` + `flutter_secure_storage`, `PBKDF2-HMAC-SHA256` offline, sincronización paralela (`Future.wait`), `txn.batch()` + `WAL`, CI en `.github/workflows/ci.yml` y **15 pruebas automatizadas aprobadas** (`6 pytest` + `9 Flutter`).

---

## 6. 🛠️ Instrucciones Paso a Paso para Compilar y Probar el Proyecto

Cualquier persona que clone o descargue este repositorio puede ejecutar y probar el sistema siguiendo estos pasos:

### 6.1. Requisitos Previos
* **Python `3.11` o superior** (para ejecutar el servidor Backend FastAPI).
* **Flutter SDK `3.x` (canal `stable`)** y **Android Studio** con *Android SDK* instalado (solo si se desea recompilar el código móvil; para probar directamente en un celular basta con usar el APK ya generado).
* **Cadena de conexión a SQLite Cloud** (solo necesaria para encender el servidor Backend; la app móvil puede probarse inicialmente en **Modo Local** incluso sin encender el Backend).

---

### 6.2. Levantar y Probar el Servidor Backend (`backend/`)

1. Abrir una terminal (**PowerShell** o **CMD**) en la raíz del proyecto y entrar a `backend`:
   ```powershell
   cd backend
   ```
2. Crear el entorno virtual de Python e instalar las dependencias *(solo la primera vez)*:
   ```powershell
   python -m venv .venv
   .\.venv\Scripts\pip install -r requirements.txt
   ```
3. Configurar las variables de entorno creando un archivo llamado **`.env`** dentro de `backend/` con el siguiente formato:
   ```env
   SQLITECLOUD_URL=sqlitecloud://<TU_NODO>.sqlite.cloud:8860/fincacontrol.sqlite?apikey=<TU_API_KEY>
   JWT_SECRET=clave_secreta_fincacontrol_2026
   JWT_EXPIRE_HOURS=72
   ```
4. *(Opcional, solo si la base de datos en SQLite Cloud está vacía)* Inicializar las 14 tablas y los 3 triggers:
   ```powershell
   .\.venv\Scripts\python.exe init_db.py
   ```
5. **Encender el servidor API** (escuchando en red local para emulador y teléfonos por Wi-Fi):
   ```powershell
   .\.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000
   ```
   * Para verificar los endpoints en el navegador, abrir: **`http://127.0.0.1:8000/docs`**
   * Para ejecutar las pruebas automáticas en vivo contra la nube (en otra terminal):
     ```powershell
     cd backend
     .\.venv\Scripts\python.exe test_api_live.py
     ```
   * **Cómo apagar el servidor:** presionar **`Ctrl + C`** dentro de la ventana de terminal donde corre `uvicorn`.

---

### 6.3. Compilar, Verificar y Ejecutar la App Móvil (`fincacontrol_app/`)

#### Opción A — Instalar directamente el APK en un teléfono Android (sin compilar)
1. Copiar el instalador generado en [`fincacontrol_app/build/app/outputs/flutter-apk/app-debug.apk`](../../fincacontrol_app/build/app/outputs/flutter-apk/app-debug.apk) al teléfono Android (por cable USB, Google Drive o WhatsApp) e instalarlo.

#### Opción B — Ejecutar desde Android Studio (Emulador o USB)
1. Abrir **Android Studio** y verificar en *Settings → Plugins* que estén instalados los complementos **Flutter** y **Dart**.
2. Hacer clic en **Open** y seleccionar específicamente la carpeta **`fincacontrol_app`** *(no abrir la carpeta raíz del repositorio)*.
3. Elegir un dispositivo Android encendido en la barra superior (por ejemplo, el emulador **`Medium Phone`** o un celular con *Depuración por USB* activa) y pulsar el botón verde **Run (`▶`)** junto a `main.dart`.

#### Opción C — Analizar, correr pruebas y compilar el APK por consola
```powershell
cd fincacontrol_app
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```
El archivo `.apk` resultante quedará listo en `fincacontrol_app/build/app/outputs/flutter-apk/app-debug.apk`.

---

### 6.4. Guion Rápido de Prueba Funcional (De Cero a Sincronización en Nube)

1. **Prueba de Primera Apertura (Estilo Play Store y Sin Internet):**
   * Abrir la app recién instalada (incluso con el servidor Backend apagado o el teléfono sin datos).
   * Completar el **Paso 1** (crear tu usuario principal y contraseña) y el **Paso 2** (nombre de finca, hierro y tanque).
   * En el **Paso 3**, elegir **`📱 Guardar en Local (Sin depender de Internet)`** y pulsar **Guardar en Local y Empezar**.
2. **Prueba de Gestión y Cambio de Usuario Offline:**
   * Entrar a **Usuarios y Roles**, crear la cuenta de un trabajador (ej. cargo *Ordeñador*) con su propio usuario y contraseña.
   * Cerrar sesión desde el menú lateral (`☰`): comprobar que **ya no vuelve a salir la configuración inicial**, sino la pantalla limpia de **Iniciar Sesión**.
   * Ingresar con el usuario y contraseña del trabajador recién creado **sin internet**: abrirá directamente la **Terminal de Campo**.
   * Registrar un ordeño rápido y observar cómo queda almacenado en la **Cola Offline `FIFO`**.
3. **Prueba de Sincronización Automática con la Base de Datos:**
   * Encender el servidor Backend en la PC y asegurarse de que el teléfono esté en la misma red Wi-Fi (ajustando si hace falta la IP local de la PC desde el ícono `⚙️` de conexión).
   * Tocar el botón **Sincronizar** en la barra superior (o esperar unos segundos al monitor automático): todos los registros creados en local (finca inicial, propietario, trabajador y ordeño) se subirán en orden `FIFO` a **`SQLite Cloud`**.
