# FincaControl 🚜🐄

**FincaControl** es una solución de software móvil diseñada para la gestión ganadera integral en fincas de doble propósito (producción de leche y carne). Permite a los pequeños y medianos productores pasar de cuadernos físicos a un sistema digital centralizado con una interfaz adaptada a cada rol: **Terminal Ligera de Carga en Campo** para el trabajador y **Vista Rápida Ejecutiva + Control Online + Historial Inmutable de Auditoría** para el Administrador.

---

## 👥 Equipo de Trabajo (Grupo 3)
* **Johan Maldonado**
* **José Chacón**

---

## 🗂️ Estructura Ordenada del Proyecto

Todo el repositorio está dividido en **4 carpetas principales** claramente separadas según su función:

```text
FincaControl-main/
├── fincacontrol_app/             # 📱 Aplicación móvil Android (Flutter + SQLite táctico local)
├── backend/                      # ⚙️ Servidor API REST (FastAPI) conectado a SQLite Cloud
├── prototipo/                    # 🎨 Prototipo interactivo web original (HTML / CSS / JS)
├── docs/                         # 📚 Documentación técnica, académica y de validación (sin duplicados)
│   ├── 01_planificacion/         # Historias de usuario, planificación y especificación de módulos
│   ├── 02_arquitectura_y_datos/  # Diagrama UML SQLite Cloud, estructuras de datos, modelo BD y resumen Fases A/B
│   ├── 03_manuales/              # Guía de usuario orientada a procesos (.md y .pdf)
│   ├── 04_validacion_usabilidad/ # Formulario, informe de evaluación y encuestas PDF (1..7)
│   └── 05_referencia_inicial/    # Enunciados, propuestas iniciales y diagramas base
└── .agents/skills/               # 🤖 Reglas de negocio y arquitectura para asistencia de desarrollo
```

---

## 🚀 Cómo Abrir y Ejecutar Cada Parte

### 1. Servidor Backend + Base de Datos (`backend/`)
El backend está desplegado en **Render** conectado 24/7 a `fincacontrol.sqlite` en **SQLite Cloud**:
* **API Producción (HTTPS):** `https://fincacontrol.onrender.com`
* **Salud del servicio:** `https://fincacontrol.onrender.com/api/v1/health`
* **Documentación interactiva (Swagger):** `https://fincacontrol.onrender.com/docs`

Para ejecución o pruebas locales (`pytest` aislado sobre SQLite temporal):
```powershell
cd backend
.\.venv\Scripts\python.exe -m pytest tests -v
.\.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000
```

### 2. Aplicación Móvil en Android Studio (`fincacontrol_app/`)
El complemento oficial de **Flutter** y la configuración de arranque (`main.dart`) ya están configurados apuntando por defecto a `https://fincacontrol.onrender.com`:
1. Abre **Android Studio** y haz clic en **Open** (*Abrir*).
2. **Importante:** Selecciona específicamente la subcarpeta **`fincacontrol_app`** (no la carpeta raíz `FincaControl-main`).
3. En la barra superior verás preseleccionado **`main.dart`**. En el selector de dispositivos (al lado de `main.dart`), elige el emulador **`Medium Phone`** (o tu teléfono Android conectado por USB con *Depuración por USB* activa) y presiona el botón verde **Ejecutar (`▶`)**.

> **Instalación directa en teléfono físico (Producción):** tienes el instalador optimizado listo en [`fincacontrol_app/build/app/outputs/flutter-apk/app-release.apk`](./fincacontrol_app/build/app/outputs/flutter-apk/app-release.apk).

### 3. Prototipo Interactivo Original (`prototipo/`)
Abre [`prototipo/index.html`](./prototipo/index.html) en Chrome o Edge para consultar el prototipo funcional completo de referencia.

---

## 🔴 El Problema y 🟢 Nuestra Solución
En las fincas productoras comúnmente se carece de mecanismos ágiles para llevar trazabilidad ordenada del ganado, la producción y las acciones del personal. **FincaControl** ofrece una aplicación móvil en **Flutter** con experiencia dual por rol (**Propuesta A**) sobre un núcleo **Primero Online** (**SQLite Cloud** de **14 tablas** + **FastAPI `/api/v1`**) complementado con una **Extensión Offline Táctica de Campo** (**SQLite local** en el teléfono con **3 tablas**: `cache_padron_activo`, `cache_referencia_resumen` y `cola_envios_campo` FIFO).

---

## 📚 Índice Completo de Documentación (`docs/`)

### 01. Planificación y Requerimientos
* 📋 [Historias de Usuario y Criterios BDD (`historias_de_usuario.md`)](./docs/01_planificacion/historias_de_usuario.md)
* 🗂️ [Planificación de Módulos y Roadmap (`PLANIFICACION_MODULOS.md`)](./docs/01_planificacion/PLANIFICACION_MODULOS.md)
* 📖 [Especificación Detallada de Módulos (`DOCUMENTACION_MODULOS.md`)](./docs/01_planificacion/DOCUMENTACION_MODULOS.md)
* 🛠️ [Plan Integral de Mejoras Técnicas y Checklist (`PLAN_DE_MEJORAS_PROYECTO.md`)](./docs/01_planificacion/PLAN_DE_MEJORAS_PROYECTO.md)

### 02. Arquitectura, Base de Datos y Backend
* 📑 **[Informe Consolidado de Últimos Avances y Guía de Pruebas (`INFORME_AVANCES_PROYECTO.md`)](./docs/02_arquitectura_y_datos/INFORME_AVANCES_PROYECTO.md)** y **[Versión PDF (Tamaño Carta • Times New Roman)](./docs/02_arquitectura_y_datos/INFORME_AVANCES_PROYECTO.pdf)**
* 📐 [Diagrama UML Relacional para SQLite Cloud (`DIAGRAMA_UML_SQLITE_CLOUD.md`)](./docs/02_arquitectura_y_datos/DIAGRAMA_UML_SQLITE_CLOUD.md)
* 🧱 [Especificación Técnica de Estructuras de Datos y Complejidad (`ESPECIFICACION_TECNICA_DATOS.md`)](./docs/02_arquitectura_y_datos/ESPECIFICACION_TECNICA_DATOS.md)
* 🗄️ [Modelo Formal de Base de Datos y API Lógica (`modelo_base_de_datos.md`)](./docs/02_arquitectura_y_datos/modelo_base_de_datos.md)
* ⚙️ [Resumen Ejecutivo de Fases A y B (`RESUMEN_FASES_A_Y_B.md`)](./docs/02_arquitectura_y_datos/RESUMEN_FASES_A_Y_B.md)

### 03. Manuales de Usuario
* 📘 [Guía de Usuario en Markdown (`GUIA_DE_USUARIO.md`)](./docs/03_manuales/GUIA_DE_USUARIO.md)
* 📄 [Guía de Usuario en PDF (`GUIA_DE_USUARIO.pdf`)](./docs/03_manuales/GUIA_DE_USUARIO.pdf)

### 04. Validación y Pruebas de Usabilidad
* 📝 [Formulario de Validación de Usabilidad (`.md`)](./docs/04_validacion_usabilidad/FORMULARIO_VALIDACION_USABILIDAD.md) y [Versión PDF](./docs/04_validacion_usabilidad/FORMULARIO_VALIDACION_USABILIDAD.pdf)
* 📊 [Informe de Resultados de Evaluación de Usabilidad (`INFORME_RESULTADOS_EVALUACION_USABILIDAD.md`)](./docs/04_validacion_usabilidad/INFORME_RESULTADOS_EVALUACION_USABILIDAD.md)
* ✅ [Informe de Validación Prototipo vs. Guía (`informe_de_validacion.md`)](./docs/04_validacion_usabilidad/informe_de_validacion.md)
* 📁 [Encuestas Aplicadas Escaneadas (`encuestas/`)](./docs/04_validacion_usabilidad/encuestas)
