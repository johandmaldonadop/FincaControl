# 📋 Guía Paso a Paso de Planificación de Módulos: FincaControl
> **Sistema de Gestión Ganadera para Fincas de Doble Propósito (Leche y Carne)**  
> **Equipo de Trabajo:** Johan Maldonado – José Chacón  
> **Fase:** Planificación y Diseño Arquitectónico

---

<a id="indice"></a>
## 📑 Índice de Módulos y Fases de Desarrollo

Haga clic en cualquiera de los módulos para consultar su desglose detallado de planificación:

1. [Fase 1: Módulo 1 - Arquitectura Primero Online + Extensión Offline de Campo, Inicio de Sesión, Gestión de Roles (Propuesta A) y Modelo de Datos](#modulo-1-arquitectura-base)
2. [Fase 2: Módulo 2 - Gestión de Inventario Bovino, Condiciones Fisiológicas y Trazabilidad Genealógica](#modulo-2-inventario-genealogia)
3. [Fase 3: Módulo 3 - Control de Producción de Doble Propósito (Leche y Carne)](#modulo-3-control-produccion)
4. [Fase 4: Módulo 4 - Gestión Sanitaria, Tratamientos y Tiempos de Retiro](#modulo-4-gestion-sanitaria)
5. [Fase 5: Módulo 5 - Gestión Reproductiva y Trazabilidad Materno-Filial](#modulo-5-gestion-reproductiva)
6. [Fase 6: Módulo 6 - Control Financiero Operativo y Costos Directos](#modulo-6-financiero-operativo)
7. [Fase 7: Módulo 7 - Vista Rápida Ejecutiva, Terminal de Carga e Historial Inmutable de Acciones](#modulo-7-dashboard-reportes)
8. [Matriz de Dependencias y Ruta Crítica de Desarrollo](#matriz-dependencias)

---

<a id="modulo-1-arquitectura-base"></a>
## 1. Módulo 1: Arquitectura Primero Online + Extensión Offline de Campo, Inicio de Sesión, Gestión de Roles (Propuesta A) y Modelo de Datos

### 🎯 Propósito del Módulo
Establecer la arquitectura base de **FincaControl** en **Flutter** bajo un enfoque **Primero Online con Extensión Offline Táctica de Campo**, un sistema formal de **Inicio de Sesión y Gestión de Usuarios/Trabajadores (`RBAC`)** y una **Experiencia Dual por Rol (Propuesta A)**. En lugar de replicar toda la base de datos histórica y financiera en cada teléfono, la **Base de Datos Relacional Central** actúa como Fuente Única de Verdad para usuarios, saldos, tanque de leche, inventario oficial, ventas, caja e **Historial Inmutable de Acciones**, mientras que el teléfono del trabajador en campo utiliza una base de datos **SQLite ligera de solo 3 tablas** (caché de padrón activo, caché de referencia y cola FIFO de envíos) para operar sin interrupciones en vaqueras o potreros sin señal.

> 📄 **Especificación Completa de Base de Datos y API Lógica:** Consultar el documento formal [`modelo_base_de_datos.md`](./modelo_base_de_datos.md) (12 tablas relacionales centrales + 3 tablas SQLite móviles + contrato REST `/api/v1`).

### 🛠️ Definiciones Arquitectónicas Aprobadas (Agnósticas de Proveedor Backend)
* **Aplicación Móvil (Cross-Platform) e Interfaz Limpia en Uso Real:** **Flutter (Dart 3+)** implementando la **Propuesta A** (una sola aplicación que tras iniciar sesión adapta su interfaz a *Terminal Ligera de Carga* para el `Trabajador / Operador` y a *Vista Rápida, Control Online y Auditoría* para el `Administrador`). **Principio de Limpieza Visual:** A diferencia del prototipo académico (que incluía bloques de texto explicativo para guiar a los evaluadores), **la aplicación en uso real no tendrá tanto texto explicativo ni será un calco literal de la Guía de Usuario**, presentando pantallas operativas limpias y directas, con micro-ayudas puntuales (*tooltips* `ℹ️`) únicamente en siglas técnicas (`GDP`, `Tiempo de Retiro`).
* **Persistencia Local Táctica en el Móvil (Offline de Campo):** **SQLite** ligero (`cache_padron_activo`, `cache_referencia_resumen` y `cola_envios_campo` FIFO) exclusivamente para consulta rápida en corral y captura de *Ordeño, Pesaje, Sanidad y Reproducción/Parto* sin señal.
* **Backend y Base de Datos Relacional Central (Tecnología e infraestructura a definir en fase posterior):** **API REST Lógica (`/api/v1`)** conectada a un esquema relacional estándar SQL de **12 tablas** que gobierna la autenticación y las operaciones **100% Online** (*Inicio de Sesión, Gestión de Usuarios y Creación de Trabajadores, Configuración, Catálogo de Razas, Carga Inicial y Compras Manuales de Animales, Venta de Leche, Venta en Canal, Finanzas e Historial de Acciones*).

### 🔐 Especificación de Inicio de Sesión (`Login`) y Gestión de Usuarios y Roles (`RBAC`)
En el prototipo web se empleó un botón superior para conmutar libremente entre roles con fines demostrativos; en la arquitectura real del proyecto, el control de acceso opera mediante los siguientes componentes:
1. **Pestaña / Pantalla de Inicio de Sesión (`🔐 Iniciar Sesión`):**
   * Solicita al usuario su **`identificador_acceso`** (usuario único o documento, ej. `admin.johan`, `pedro.ordeno`) y su **Contraseña o PIN numérico de acceso**.
   * Valida contra la tabla central `usuarios` (`POST /api/v1/auth/login`) que las credenciales sean correctas y que la cuenta esté activa (`activo = TRUE`).
   * **Enrutamiento Automático por Rol (Propuesta A):**
     * Si `rol == 'ADMINISTRADOR'`: Abre la experiencia gerencial (`📊 Vista Rápida (Admin)`, Configuración, Gestión de Usuarios, Inventario, Ventas, Finanzas e `📜 Historial de Acciones`).
     * Si `rol == 'OPERADOR'` (`Trabajador`): Abre directamente la **`📱 Terminal de Carga`** con las 4 tarjetas operativas y el buscador de corral, ocultando y bloqueando cualquier ruta administrativa o financiera.
   * **Sesión Persistente en Campo (Soporte Offline):** Tras iniciar sesión en línea al comienzo de la jornada, el token y perfil del trabajador quedan almacenados de forma segura en el dispositivo, permitiéndole abrir la app en potreros sin cobertura y sellar cada captura en `cola_envios_campo` con su `id_usuario` y `nombre_completo` reales. Al cerrar sesión, el sistema verifica preventivamente si existen registros pendientes en la cola local para evitar pérdidas o confusión de autoría.
2. **Pestaña / Submódulo de Gestión de Usuarios y Trabajadores (`👥 Gestión de Usuarios y Roles` — Exclusivo `Administrador Online`):**
   * Disponible únicamente para el `Administrador` con conexión en línea dentro de `⚙️ 1. Configuración` / `👥 Usuarios y Roles`:
     * **Alta de Trabajadores y Administradores (`POST /api/v1/usuarios`):** Permite al Administrador crear cuentas para los trabajadores de la finca registrando `nombre_completo`, `cedula_telefono`, `cargo_finca` (*Ordeñador*, *Vaquero de Corral / Manga*, *Encargado Sanitario / Reproducción*, *Mayordomo*), `identificador_acceso`, contraseña/PIN inicial y `rol` (`OPERADOR` o `ADMINISTRADOR`).
     * **Directorio y Monitoreo de Accesos (`GET /api/v1/usuarios`):** Muestra la nómina de usuarios del sistema, su rol, cargo operativo, estado (`🟢 Activo` / `🔴 Suspendido`) y fecha/hora de su último acceso o sincronización (`ultimo_acceso_en`).
     * **Restablecimiento de Credenciales y Edición (`PUT /api/v1/usuarios/{id}`):** Permite al Administrador cambiar el PIN/contraseña de un trabajador si lo olvida o actualizar su cargo/rol.
     * **Suspensión / Desactivación Lógica sin Borrado Físico (`PATCH /api/v1/usuarios/{id}/estado`):** Cuando un trabajador deja de laborar en la finca, el Administrador cambia su estado a **`activo = FALSE`** (nunca se borra con `DELETE`). Esto bloquea inmediatamente su inicio de sesión y sincronización, pero **conserva intacta su autoría histórica** en todos los ordeños, pesajes, tratamientos, partos y en el `📜 Historial de Acciones`.
   * Todo movimiento sobre cuentas de usuario queda auditado de forma inmutable en `historial_acciones`.

### 🔄 Flujo Operativo: Inicio de Sesión ➔ Servidor Central (Online) ➔ Terminal de Campo (Offline Táctico) ➔ Vista Rápida & Auditoría
1. **Autenticación y Gobierno Online del Administrador:** El `Administrador` inicia sesión, registra las cuentas de sus trabajadores (`OPERADOR`) y configura la finca, razas, precios e inventario inicial directamente en línea contra la Base de Datos Central.
2. **Captura Rápida en Campo (En Línea o Sin Señal):** El `Trabajador` inicia sesión y opera desde su `📱 Terminal de Carga` (interfaz limpia sin textos explicativos extensos). Si hay señal, impacta directo el servidor; si no hay señal, valida el `N° Identificador` y el semáforo de retiro contra `cache_padron_activo` y guarda el evento en `cola_envios_campo` conservando su `id_usuario` y la hora real de captura en campo. Al recuperar red, el lote se sincroniza en orden FIFO (`POST /api/v1/campo/sincronizar-lote`).
3. **Vista Rápida e Historial Inmutable (`historial_acciones`):** El `Administrador` supervisa los KPIs al instante en su `📊 Vista Rápida` y audita cualquier acción realizada tanto por él como por cada trabajador identificado nominalmente en el **`📜 Historial de Acciones`** inmutable (con doble marca de tiempo: hora real de campo y hora de recepción en servidor).


---

<a id="modulo-2-inventario-genealogia"></a>
## 2. Módulo 2: Gestión de Inventario Bovino, Condiciones Fisiológicas y Trazabilidad Genealógica

### 🎯 Propósito del Módulo
Digitalizar el censo del rebaño bovino, constituyendo el núcleo del sistema. Permite identificar de manera individual cada res mediante su **Número Identificador**, registrar la descripción de su **Hierro** (propietario y procedencia conforme a la tradición ganadera venezolana), clasificar a los animales según su **condición fisiológica / etapa de desarrollo** y estado de **preñez**, gestionar un catálogo extensible de **razas** y consultar su genealogía para evitar consanguinidad (endogamia) en futuros empadres.

### 🧩 Entidades del Modelo de Dominio
* **`Animal`**:
  * `ID_Numero`: Número identificador único del animal dentro del rebaño activo de la finca (ej. `042`, `104`, `201`).
  * `Hierro`: Descripción de la marca de hierro quemado/frío que indica propietario y procedencia.
  * `Nombre_Alias`: Nombre o apodo del ejemplar (**opcional** para rebaños grandes).
  * `Fecha_Nacimiento`: Fecha de nacimiento (**opcional** en alta manual; **automática** al nacer por parto).
  * `ID_Lote`: Ubicación actual del animal en un lote o potrero de la finca (**Ubicar lote**).
  * `Sexo`: *Hembra* o *Macho*.
  * `Raza`: Referencia al catálogo de razas (base + personalizadas por finca).
  * `Proposito`: *Leche*, *Carne / Ceba*, *Doble Propósito*.
  * `Condicion_Fisiologica`: Etapa normalizada (10 categorías): **Hembras** (*Becerra*, *Mauta*, *Novilla*, *Vaca parida*, *Vaca escotera*) y **Machos** (*Becerro*, *Maute*, *Novillo / Torete*, *Toro*, *Toro Reproductor*). Se elimina la redundancia *Vaca seca* (unificada en *Vaca escotera*) y se simplifica *Novilla de vientre* a *Novilla*.
  * `Esta_Prenada`: Booleano (`Sí` / `No`), aplicable únicamente a *Novilla*, *Vaca parida* y *Vaca escotera*. Si se marca `Sí` al registrar el animal, solicita **Tipo de servicio** (*Monta Natural* o *Inseminación*), **Fecha de salto/inseminación** y **Padrote utilizado** (o **Toro de inseminación**).
  * `Fecha_Ultimo_Parto`: Fecha del último parto para calcular **tiempo de vaca vacía después del parto** (días abiertos).
  * `Estado_Actual`: *Activo*, *Vendido / Canal*, *Muerto*, *Descarte*.
* **`LoteFinca` (`LOTES`)**: `ID_Lote`, `ID_Finca`, `Nombre_Lote`, `Tipo_Lote`, `Descripcion`. Permite ubicar animales en lotes y visualizar la **cantidad de cabezas por lote**.
* **`ToroInseminacion` (`TOROS_INSEMINACION`)**: `ID_Toro_IA`, `ID_Finca`, `Codigo_Pajuela`, `Nombre_Toro`, `Raza`, `Procedencia`, `Dosis_Disponibles`. Catálogo dedicado para registrar toros de inseminación artificial.
* **`CatalogoRaza`**: `ID_Raza`, `Nombre_Raza`, `Es_Personalizada`.
* **Relaciones Genealógicas:** `Madre (0..1)` y `Padre (0..1)` seleccionados mediante **buscadores filtrados por sexo** (Madre = solo hembras; Padre = solo machos o toros de inseminación), nunca mediante listas masivas de botones.

### 🐄 Etapas y Clasificación Fisiológica Normalizada (10 Categorías)
1. **Becerro / Becerra:** Cría lactante (`< 180 kg`).
2. **Maute / Mauta:** Levante post-destete (`180 kg` hasta `300 kg`).
3. **Novilla (Hembras > 300 kg):** Hembra en etapa reproductiva hasta su primer parto (**transición automática** desde `Mauta` al registrar un pesaje `> 300 kg`). Puede estar *Preñada* o *Vacía* (*Registro de novillas vacías*).
4. **Novillo / Torete (Machos 300 – 449 kg):** Macho en crecimiento/ceba intermedia.
5. **Toro (Machos ≥ 450 kg) y Toro Reproductor:** Macho adulto general (`Toro`) y padrote activo de monta natural (`Toro Reproductor`).
6. **Vaca (Hembra adulta tras primer parto):**
   * **Vaca parida:** En lactancia (**categoría operativa `Para Ordeño`**); puede estar vacía (registrando días vacía post-parto) o preñada.
   * **Vaca escotera:** Vaca fuera de ordeño / seca (unifica *Vaca seca*); puede estar preñada en descanso pre-parto o vacía (**Ganado escotero por revisar**).

### 📝 Desglose de Funcionalidades Paso a Paso
1. **Registro de Animales con Distinción entre Número Identificador, Hierro y Regla de Altas:**
   * **Número Identificador (`numero_identificador`):** Campo obligatorio y único en el rebaño activo que identifica individualmente a la res (preservando además un `id_animal` interno inmutable).
   * **Descripción del Hierro (`hierro`):** Campo descriptivo para registrar las iniciales, letras o figura del hierro que acredita propietario y procedencia del animal.
   * **Gobernanza de Incorporación:** La carga inicial del censo y las compras externas son **exclusivas del `Administrador` en modo `Online`**; los trabajadores en campo únicamente incorporan nuevos animales de forma automática cuando nace una cría al registrar un **Parto** (con asignación automática del `numero_identificador` de la madre y prellenado del hierro oficial).
2. **Registro Personalizado y Persistente de Razas:**
   * Selector con razas predeterminadas (*Gyr Mestizo*, *Carora F1*, *Brahman*, *Guzerá*, *Pardo Suizo*, *Senepol*, *Romosinuano*) e interfaz integrada para **registrar nuevas razas personalizadas**, las cuales quedan almacenadas en el catálogo local para ser reutilizadas en el registro de otros animales.
3. **Clasificación por Condición Fisiológica y Validación de Preñez:**
   * Selección dinámica de la condición fisiológica coherente con el sexo del animal (si es `Macho`: *Becerro*, *Maute*, *Novillo / Torete*, *Toro Reproductor*; si es `Hembra`: *Becerra*, *Mauta*, *Novilla de vientre*, *Vaca parida*, *Vaca escotera*, *Vaca seca*).
   * Control explícito **¿Está Preñada? (`Sí / No`)**: Se habilita exclusivamente para hembras aptas (*Novilla* y *Vaca*). Si se selecciona un macho o una becerra/mauta, el sistema bloquea o marca automáticamente como *"No aplica"*. Asimismo, en *Vaca escotera* y *Vaca seca* se preselecciona `Preñada = Sí` según su definición zootécnica.
4. **Hoja de Vida Digital y Árbol Genealógico (Por Número Identificador):**
   * Vista consolidada con `ID_Numero`, descripción del `Hierro`, condición fisiológica, estado de preñez, raza y último peso.
   * Vista jerárquica de ascendencia donde la **Madre** y el **Padre** se guardan y muestran por su **Número Identificador (`#ID_Numero`)**.
5. **Módulo de Bajas, Venta en Canal y Liberación del Número Identificador:**
   * Al desincorporar un animal por venta en canal, se conserva su registro histórico (con su número y hierro) y se libera su **Número Identificador (`ID_Numero`)** para que pueda asignarse a nuevas crías.
6. **Motor de Búsqueda y Filtros de Rebaño:**
   * Filtrado dinámico por condición fisiológica, estado de preñez (preñadas vs. vacías), raza, sexo, hierro de procedencia y propósito.

### ⚠️ Consideraciones de Campo (Offline)
* Búsqueda indexada en SQLite por **Número Identificador (`ID_Numero`)** y por **Hierro** para respuesta instantánea en la manga de manejo o corral.
* El catálogo personalizado de razas se guarda localmente en SQLite/`localStorage` para estar disponible sin conexión.

### 📌 Checklist de Planificación
- [x] Separación de atributos entre `ID_Numero` (identificador individual y clave de genealogía materna/paterna) y `Hierro` (descripción de iniciales/figura de propietario y procedencia).
- [x] Catálogo extensible de razas bovinas con opción de crear y guardar nuevas razas desde los formularios de alta y parto.
- [x] Clasificación por condiciones fisiológicas venezolanas (*Becerro/a*, *Maute/a*, *Novillo/Novilla*, *Toro Reproductor*, *Vaca parida*, *Vaca escotera*, *Vaca seca*) e indicador de preñez exclusivo para hembras.

[⬆ Volver al Índice](#indice)

---

<a id="modulo-3-control-produccion"></a>
## 3. Módulo 3: Control de Producción de Doble Propósito (Leche y Carne)

### 🎯 Propósito del Módulo
Registrar y analizar las dos fuentes primarias de rendimiento económico en fincas de doble propósito: la producción lechera diaria y la ganancia de peso para carne. Permite identificar las vacas de alta producción y los lotes de levante y ceba más eficientes según su etapa fisiológica.

### 🧩 Entidades del Modelo de Dominio
* **`RegistroOrdeno`**: `ID_ordeno`, `Fecha_Hora`, `Cantidad_Litros`, `Jornada` (*Mañana*, *Tarde*), `Animal_Numero (1)`.
* **`RegistroPesaje`**: `ID_pesaje`, `Fecha`, `Peso_Kg`, `Condicion_Fisiologica_Actual`, `Animal_Numero (1)`.

### 📝 Desglose de Funcionalidades Paso a Paso
1. **Submódulo de Ordeño Diario:**
   * **Entrada Individual Rápida:** Búsqueda por **Número Identificador (`ID_Numero`)** de la vaca (filtrando hembras en condición `Vaca parida` / lactancia) y registro de litros por jornada (mañana/tarde).
   * **Modo Carga Masiva / Lista de Vaquera:** Formulario en tabla para ingresar rápidamente los litros de todo el lote de ordeño sin cambiar de pantalla.
   * Acumulados diarios de producción global de la finca (litros totales del día).
2. **Submódulo de Pesaje y Control de Carne por Etapa Fisiológica:**
   * Registro de pesajes periódicos en báscula física o cinta bovinométrica identificando al animal por su `ID_Numero`.
   * **Cálculo Automático de Ganancia Diaria de Peso (GDP):**  
     $$\text{GDP} = \frac{\text{Peso Actual} - \text{Peso Anterior}}{\text{Días transcurridos}}$$
   * **Transición Automática de Etapa Fisiológica por Peso:** Al registrar un pesaje en manga, el sistema actualiza automáticamente la condición fisiológica del animal en crecimiento (`Becerra/o ≥ 180 kg → Mauta/e`; **`Mauta > 300 kg → Novilla`**; `Maute ≥ 300 kg → Novillo / Torete`; `Novillo / Torete ≥ 450 kg → Toro`), sin degradar ni alterar etapas adultas reproductivas.
3. **Analítica de Productividad:**
   * Curvas de lactancia (días en lactancia vs. litros/día).
   * Promedios de producción por animal, por lote y comparativa entre temporadas (verano/invierno).

### ⚠️ Consideraciones de Campo (Offline)
* Teclado numérico predeterminado en formularios para acelerar la digitación durante la faena.
* Validación de rangos lógicos (ejemplo: alertar si se digitan >40 litros en una jornada o pesos incoherentes para evitar errores de dedo).

### 📌 Checklist de Planificación
- [ ] Definición de fórmulas de cálculo de promedios de lactancia normalizada (305 días).
- [ ] Sugerencia automática de cambio de condición fisiológica cuando un animal alcanza el peso/edad de transición (ej. de *Becerro* a *Maute* o de *Maute* a *Novillo*).
- [ ] Diseño de gráficos ligeros renderizables en local sin bibliotecas pesadas.

[⬆ Volver al Índice](#indice)

---

<a id="modulo-4-gestion-sanitaria"></a>
## 4. Módulo 4: Gestión Sanitaria, Tratamientos y Tiempos de Retiro

### 🎯 Propósito del Módulo
Garantizar la salud del rebaño y salvaguardar la inocuidad alimentaria. El control estricto de los **Tiempos de Retiro** (período de carencia de medicamentos en leche y carne) evita la contaminación de la leche entregada al centro de acopio y la venta de reses con trazas de fármacos.

### 🧩 Entidades del Modelo de Dominio
* **`EventoSanitario`**: `ID_Sanidad`, `Tipo_Evento` (*Vacunación*, *Desparasitación*, *Tratamiento Antibiótico*, *Vitaminización*), `Fecha_Aplicacion`, `Producto_Usado`, `Dias_Retiro_Leche`, `Dias_Retiro_Carne`, `Animales_Numero (1..*)`.

### 📝 Desglose de Funcionalidades Paso a Paso
1. **Registro de Eventos y Campañas Sanitarias:**
   * Registro individual por `ID_Numero` (para animales enfermos en enfermería/corral).
   * Registro colectivo/en lote (ej. vacunación oficial de ley según INSAI contra Fiebre Aftosa, Rabia, Brucelosis en hembras o pruebas serológicas de Brucelosis y Tuberculosis).
2. **Semáforo y Alertas de Tiempos de Retiro (Punto Crítico):**
   * Cálculo automático de fecha de liberación:  
     $$\text{Fecha de Fin de Retiro} = \text{Fecha de Aplicación} + \text{Días de Retiro}$$
   * **Alerta visual roja en el módulo de ordeño:** Bloqueo o advertencia si el ordeñador intenta registrar leche comercializable de una vaca bajo tratamiento.
   * **Alerta visual en bajas/ventas:** Bloqueo preventivo de venta para matadero de animales dentro del tiempo de retiro de carne.
3. **Calendario y Programación Sanitaria:**
   * Programación de revacunaciones y refuerzos periódicos.
   * Historial clínico acumulado por animal en su hoja de vida.

### ⚠️ Consideraciones de Campo (Offline)
* El cálculo del vencimiento de la cuarentena del fármaco debe realizarse localmente en el dispositivo utilizando el reloj interno.
* Alertas visuales destacadas incluso sin conectividad a internet.

### 📌 Checklist de Planificación
- [ ] Vademécum básico precargado con fármacos comunes y sus días de retiro sugeridos.
- [ ] Reglas de negocio para el bloqueo preventivo en pantallas de ordeño y ventas.
- [ ] Registro de firma o responsable de la aplicación sanitaria.

[⬆ Volver al Índice](#indice)

---

<a id="modulo-5-gestion-reproductiva"></a>
## 5. Módulo 5: Gestión Reproductiva y Trazabilidad Materno-Filial

### 🎯 Propósito del Módulo
Monitorear y optimizar los ciclos reproductivos de las hembras bovinas (*Novillas*, *Vacas paridas* y *Vacas escoteras*). Actualiza dinámicamente la condición fisiológica y preñez, controla el **catálogo de toros de inseminación**, mide el **tiempo de preñez (`> 240 días` por parir)** y el **tiempo de vaca vacía después del parto**, ofrece listados dedicados de **vacas vacías**, **novillas vacías** y **ganado escotero por revisar**, y automatiza el alta de crías con `fecha_nacimiento`.

### 🧩 Entidades del Modelo de Dominio
* **`EventoReproductivo`**: `ID_Reproduccion`, `Tipo_Evento` (*Celo*, *Monta Natural*, *Inseminación Artificial*, *Palpación/Diagnóstico*, *Secado*, *Parto*, *Aborto*), `Fecha_Evento`, `Resultado`, `Observaciones`, `Hembra_Numero (1)`, `Macho_Numero (0..1)`, `ID_Toro_Inseminacion (0..1)`.
* **`ToroInseminacion` (`TOROS_INSEMINACION`)**: `ID_Toro_IA`, `Codigo_Pajuela`, `Nombre_Toro`, `Raza`, `Procedencia`, `Dosis_Disponibles`.

### 📝 Desglose de Funcionalidades Paso a Paso
1. **Registro de Ciclo, Servicios y Catálogo de Toros de Inseminación:**
   * Selección de hembras aptas (*Novilla*, *Vaca parida*, *Vaca escotera*) por `ID_Numero`.
   * Registro de **Monta Natural** (buscador de padrotes machos de la finca) o **Inseminación Artificial** (selector del catálogo `TOROS_INSEMINACION`), guardando siempre **Fecha de salto / inseminación** y **Padrote utilizado**.
2. **Diagnóstico, Días de Preñez y Alertas Reproductivas:**
   * Calcula **Tiempo de preñez (días)** desde la fecha de salto/IA y proyecta fecha estimada de parto (`+283 días`).
   * **Alerta "Vacas por parir (> 240 días de preñada)"** y alerta de **Secado** (`-60 días` antes del parto).
   * Al registrar **Secado**, la vaca pasa a **`Vaca escotera`** manteniendo `Esta_Prenada = Sí`.
   * **Listados de Control:** *Vacas por parir (> 240d)*, *Vacas vacías* (mostrando **días vacía después del parto**), *Novillas vacías* y *Ganado escotero por revisar* (escoteras vacías vs. preñadas).
3. **Atención y Registro de Partos (Alta Automática de Cría con Fecha de Nacimiento):**
   * Da de alta a la cría con `ID_Numero`, `Hierro`, `Nombre_Alias` (**opcional**), `Sexo` (`Becerro`/`Becerra`), `Raza`, `Peso_Kg`, `id_lote` y **`fecha_nacimiento = fecha_evento` (automática)**.
   * Actualiza a la madre a **`Vaca parida`**, `Esta_Prenada = No` y `fecha_ultimo_parto = fecha_evento`.

### ⚠️ Consideraciones de Campo (Offline)
* El motor local debe recalcular automáticamente la condición fisiológica (*Vaca parida*, *Vaca escotera*, *Vaca seca*) y el indicador booleano de preñez (`Esta_Prenada`) tras cada evento registrado.

### 📌 Checklist de Planificación
- [x] Matriz de transición de condiciones fisiológicas y estado de preñez de la hembra.
- [x] Algoritmo de cálculo de fechas de secado y fecha estimada de parto.
- [x] Flujo integrado: "Registrar Parto -> Dar de Alta al Becerro/a con N° Identificador, Hierro descriptivo y Madre por N° Identificador".

[⬆ Volver al Índice](#indice)

---

<a id="modulo-6-financiero-operativo"></a>
## 6. Módulo 6: Control Financiero Operativo y Costos Directos

### 🎯 Propósito del Módulo
Brindar claridad financiera sobre los ingresos y egresos cotidianos de la explotación ganadera. Permite al productor conocer la rentabilidad real de la finca sin requerir la complejidad de un software contable fiscal o tributario.

### 🧩 Entidades del Modelo de Dominio
* **`TransaccionFinanciera`**: `ID_Transaccion`, `Tipo` (*Ingreso*, *Egreso*), `Categoria`, `Monto`, `Fecha`, `Descripcion`, `Usuario (1)`.

### 📝 Desglose de Funcionalidades Paso a Paso
1. **Libro de Caja y Flujo de Operación:**
   * **Ingresos:** Venta de leche (litros x precio), venta de animales por categoría fisiológica (becerros destetados, mautes, novillos gordos en pie/canal, vacas o toros de descarte), venta de subproductos (queso, cuajada, estiércol).
   * **Egresos:** Compra de concentrado/alimento, medicamentos veterinarios, sal mineralizada, pago de jornales/nómina, mantenimiento de cercas y potreros, combustible.
2. **Cálculo de Costos Directos de Producción:**
   * Cálculo del costo estimado por litro de leche producido:  
     $$\text{Costo/Litro} = \frac{\sum \text{Egresos Operativos de Lechería}}{\text{Total Litros Producidos}}$$
   * Estimación de margen bruto por venta de animales de ceba.
3. **Cierres Financieros Periódicos:**
   * Balance operativo semanal, quincenal y mensual (Total Ingresos - Total Egresos = Utilidad Operativa).
   * Visualización del flujo de caja acumulado.

### ⚠️ Consideraciones de Campo (Offline)
* Registro de transacciones con soporte a múltiples monedas o tasas de cambio de referencia si la región lo amerita.
* Protección de acceso: solo visible para usuarios con rol de Administrador.

### 📌 Checklist de Planificación
- [ ] Catálogo estándar de categorías de ingresos y gastos agropecuarios.
- [ ] Algoritmo de prorrateo para costos directos de leche vs. carne.
- [ ] Plantillas de resumen de flujo de caja en formato descargable/imprimible.

[⬆ Volver al Índice](#indice)

---

<a id="modulo-7-dashboard-reportes"></a>
## 7. Módulo 7: Vista Rápida Ejecutiva, Terminal de Carga en Campo e Historial Inmutable de Acciones

### 🎯 Propósito del Módulo
Materializar en Flutter la **Propuesta A** de experiencia dual y garantizar trazabilidad forense completa:
1. **`📱 Terminal de Carga` (`Trabajador / Operador`):** Interfaz ergonómica de campo con 4 tarjetas táctiles gigantes (*Ordeño, Pesaje, Sanidad, Reproducción/Parto*), buscador instantáneo en corral por `numero_identificador` con semáforo sanitario y monitor de la cola offline FIFO (`cola_envios_campo`).
2. **`📊 Vista Rápida (Admin)` (`Administrador`):** Lectura ejecutiva inmediata en el móvil de los KPIs consolidados en la Base de Datos Central (*Tanque, Rebaño Activo, Retiros Sanitarios, Utilidad en Caja, Alertas y Últimas Acciones*).
3. **`📜 Historial de Acciones` (`historial_acciones` — Exclusivo `Administrador`):** Bitácora cronológica e **inmutable (*append-only*)** de absolutamente toda operación o cambio realizado por el `Administrador` o por cualquier `Trabajador` (tanto `Online` como `Offline sincronizado`).

### 🧩 Integración de Entidades
Cruza datos en el Servidor Central de `configuracion_finca`, `animales`, `catalogo_razas`, `registros_ordeno`, `registros_pesaje`, `eventos_sanitarios`, `eventos_reproductivos`, `ventas_leche`, `ventas_canal`, `transacciones_financieras` e `historial_acciones`.

### 📝 Desglose de Funcionalidades Paso a Paso
1. **Vista Rápida Ejecutiva del Administrador (`GET /api/v1/resumen-ejecutivo`):**
   * Tarjetas resumen: Litros disponibles en tanque y ordeño del día, total de animales activos (preñadas y ventas en canal), vacas en retiro sanitario activo y utilidad neta en caja.
   * Semáforo operativo diario de alertas rojas (retiro sanitario vigente) y ámbar (secados programados ~60 días antes del parto), más resumen de las últimas 4 acciones registradas en la finca.
2. **Terminal Ligera de Carga de Datos en Campo (`Trabajador`):**
   * Consulta instantánea sin internet sobre `cache_padron_activo` y envío en lote cronológico FIFO al reconectar (`POST /api/v1/campo/sincronizar-lote`).
3. **Historial General Inmutable de Acciones (`GET /api/v1/historial-acciones`):**
   * Registro automático sin posibilidad de edición ni borrado con usuario, rol, módulo, acción, entidad afectada, detalle del cambio, origen de red (`Online` vs. `Offline sincronizado`), **hora real de captura en campo** y **hora de recepción en servidor**.
   * Filtros combinados por Rol/Autor, Módulo, Origen de Red y búsqueda de texto libre.

### ⚠️ Consideraciones de Conectividad
* El Administrador consulta los indicadores en tiempo real desde la Base de Datos Central (y conserva en `cache_referencia_resumen.resumen_ejecutivo_json` el último snapshot de solo lectura cuando está en tránsito sin cobertura).

### 📌 Checklist de Planificación
- [x] Diseño validado en prototipo de `📱 Terminal de Carga`, `📊 Vista Rápida (Admin)` e `📜 Historial de Acciones`.
- [x] Modelo relacional de `historial_acciones` con doble marca de tiempo e idempotencia por `id_cola_uuid` en [`modelo_base_de_datos.md`](./modelo_base_de_datos.md).

[⬆ Volver al Índice](#indice)

---

<a id="matriz-dependencias"></a>
## 8. Matriz de Dependencias y Ruta Crítica de Desarrollo

Para planificar el desarrollo ágil de **FincaControl**, se recomienda seguir esta secuencia lógica basada en la jerarquía de dependencias del modelo de datos:

```mermaid
flowchart TD
    M1["Módulo 1: Arquitectura Primero Online + Cola Campo\n(BD Central 12 Tablas, SQLite Móvil 3 Tablas, Propuesta A)"] --> M2["Módulo 2: Inventario Bovino y Genealogía\n(N° Identificador, Hierro, Razas, Etapa, Altas Admin Online)"]
    
    M2 --> M3["Módulo 3: Control de Producción\n(Ordeño, Tanque y Pesajes con GDP)"]
    M2 --> M4["Módulo 4: Gestión Sanitaria\n(Tratamientos y Tiempos de Retiro)"]
    M2 --> M5["Módulo 5: Gestión Reproductiva\n(Preñez, Secado y Partos con Alta de Cría en Campo)"]
    
    M1 --> M6["Módulo 6: Control Financiero Online\n(Ingresos, Gastos y Costo Directo/Litro)"]
    
    M3 --> M7["Módulo 7: Vista Rápida, Terminal de Campo\ne Historial Inmutable de Acciones"]
    M4 --> M7
    M5 --> M7
    M6 --> M7

    style M1 fill:#e1f5fe,stroke:#0288d1,stroke-width:2px
    style M2 fill:#e8f5e9,stroke:#388e3c,stroke-width:2px
    style M3 fill:#fff3e0,stroke:#f57c00,stroke-width:2px
    style M4 fill:#fce4ec,stroke:#c2185b,stroke-width:2px
    style M5 fill:#f3e5f5,stroke:#7b1fa2,stroke-width:2px
    style M6 fill:#efebe9,stroke:#5d4037,stroke-width:2px
    style M7 fill:#e0f2f1,stroke:#00796b,stroke-width:2px
```

### 🗓️ Fases Sugeridas de Implementación (Roadmap)

| Fase | Módulo | Entregable Clave | Dependencia Previa |
| :--- | :--- | :--- | :--- |
| **Fase 1 (Sprint 1)** | Módulo 1 (Arquitectura Base y Roles) | Esquema relacional central (12 tablas incl. `usuarios` e `historial_acciones`), pantalla de Inicio de Sesión (`Login`), gestión de trabajadores por el Admin Online (`RBAC` Propuesta A) y SQLite móvil ligero (3 tablas). | Ninguna |
| **Fase 2 (Sprint 2)** | Módulo 2 (Inventario Bovino) | Altas manuales Online (`Admin`), N° Identificador vs. Hierro, catálogo maestro de razas, etapas fisiológicas, preñez, genealogía y venta en canal. | Módulo 1 |
| **Fase 3 (Sprint 3)** | Módulo 3 (Producción) | Ordeño diario (Online/Cola Campo), despacho Online de tanque y pesajes con cálculo de GDP. | Módulo 2 |
| **Fase 4 (Sprint 4)** | Módulo 4 (Sanidad) | Tratamientos sanitarios (Online/Cola Campo) y bloqueo inmediato por tiempos de retiro en leche y carne. | Módulo 2 |
| **Fase 5 (Sprint 5)** | Módulo 5 (Reproducción) | Preñez, secado y registro de Parto en campo con alta automática de becerro/a vinculada al N° Identificador materno. | Módulo 2 y Módulo 4 |
| **Fase 6 (Sprint 6)** | Módulo 6 (Financiero Online) | Libro de ingresos/egresos centralizado y cálculo de costo directo por litro (`$/L`). | Módulo 1 y Módulo 3 |
| **Fase 7 (Sprint 7)** | Módulo 7 (Experiencias & Auditoría) | `📱 Terminal de Carga`, `📊 Vista Rápida (Admin)`, sincronización FIFO de campo e `📜 Historial de Acciones` inmutable. | Módulos 1 al 6 |

---

[⬆ Volver al Índice](#indice)
