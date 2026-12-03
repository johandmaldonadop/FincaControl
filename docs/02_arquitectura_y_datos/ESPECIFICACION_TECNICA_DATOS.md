# 📐 Especificación Técnica de Datos: FincaControl

> **Proyecto:** FincaControl — Sistema de Gestión Ganadera de Doble Propósito (Leche y Carne)  
> **Documento:** Especificación Técnica de Datos (Modelo Entidad-Relación, Restricciones, Índices, DDL y Estructuras de Datos)  
> **Enfoque Arquitectónico:** **Primero Online** (Base de Datos Relacional Central como Única Fuente de Verdad) + **Extensión Offline Táctica de Campo** (SQLite Ligero en el Dispositivo Móvil Android/Flutter)  
> **Experiencia por Rol:** **Propuesta A** — *Vista Rápida y Control* (`ADMINISTRADOR`) vs. *Terminal Ligera de Carga* (`OPERADOR / Trabajador`)  
> **Independencia Tecnológica:** SQL relacional estándar (compatible con PostgreSQL / MySQL / SQL Server en servidor) + SQLite 3 en cliente móvil Flutter (Dart 3+).

---

## 📑 Índice General

1. [Arquitectura de Persistencia y Principios de Diseño de Datos](#1-arquitectura-de-persistencia-y-principios-de-diseño-de-datos)
2. [Modelo Entidad-Relación (Diagramas ER con Tipos, Llaves y Cardinalidades)](#2-modelo-entidad-relación-diagramas-er-con-tipos-llaves-y-cardinalidades)
   * [2.1 Mapa Relacional Panorámico (12 Tablas Centrales + 3 Tablas SQLite)](#21-mapa-relacional-panorámico-12-tablas-centrales--3-tablas-sqlite)
   * [2.2 Diagrama ER — Dominio 1: Configuración, Censo Bovino y Producción de Carne](#22-diagrama-er--dominio-1-configuración-censo-bovino-y-producción-de-carne)
   * [2.3 Diagrama ER — Dominio 2: Leche, Sanidad (Retiros) y Reproducción / Partos](#23-diagrama-er--dominio-2-leche-sanidad-retiros-y-reproducción--partos)
   * [2.4 Diagrama ER — Dominio 3: Ventas, Finanzas, Usuarios (RBAC) y Auditoría Inmutable](#24-diagrama-er--dominio-3-ventas-finanzas-usuarios-rbac-y-auditoría-inmutable)
   * [2.5 Diagrama ER — Base de Datos Local Móvil (SQLite Ligero)](#25-diagrama-er--base-de-datos-local-móvil-sqlite-ligero)
3. [Diccionario de Datos: Tipos, Llaves (`PK`/`FK`/`UK`) y Restricciones](#3-diccionario-de-datos-tipos-llaves-pkfkuk-y-restricciones)
4. [Catálogo de Índices y Restricciones de Integridad + DDL SQL Completo](#4-catálogo-de-índices-y-restricciones-de-integridad--ddl-sql-completo)
5. [Estructuras de Datos en Memoria y Diseño Algorítmico (Aplicación Flutter / Dart)](#5-estructuras-de-datos-en-memoria-y-diseño-algorítmico-aplicación-flutter--dart)
   * [5.1 Matriz de Estructuras de Datos en Memoria y Complejidad](#51-matriz-de-estructuras-de-datos-en-memoria-y-complejidad)
   * [5.2 Enumeraciones Cerradas (`enum`) y Tipos de Dominio](#52-enumeraciones-cerradas-enum-y-tipos-de-dominio)
   * [5.3 Estructuras de Modelos de Dominio (Clases Dart)](#53-estructuras-de-modelos-de-dominio-clases-dart)
   * [5.4 Contratos de Intercambio JSON (DTOs REST `/api/v1` y `payload_json` Offline)](#54-contratos-de-intercambio-json-dtos-rest-apiv1-y-payload_json-offline)
   * [5.5 Flujo Completo de Datos (Formulario ➔ Memoria ➔ SQLite ➔ API ➔ BD Central)](#55-flujo-completo-de-datos-formulario--memoria--sqlite--api--bd-central)

---

## 1. Arquitectura de Persistencia y Principios de Diseño de Datos

El diseño técnico de datos de **FincaControl** responde a la realidad operativa de las fincas ganaderas de doble propósito en Venezuela, donde la conectividad en vaqueras y potreros es intermitente, pero el control financiero, sanitario y de inventario exige consistencia transaccional estricta:

1. **Fuente Única de Verdad en Servidor Central (12 tablas relacionales):**
   * Toda operación maestra, comercial, financiera, de personal (`usuarios`) y la bitácora inmutable (`historial_acciones`) se valida y persiste en la **Base de Datos Relacional Central**.
2. **Almacenamiento Local Ligero en Móvil (SQLite de 3 tablas):**
   * El teléfono **no replica** el histórico completo ni las finanzas. Solo mantiene una caché indexada del padrón activo (`cache_padron_activo`), parámetros/resumen de lectura (`cache_referencia_resumen`) y una **Cola FIFO Outbox** (`cola_envios_campo`) para capturas sin señal.
3. **Separación de Identidad Técnica vs. Identidad Ganadera:**
   * Cada bovino posee una clave primaria técnica inmutable (`id_animal`, UUID v4) que preserva su trazabilidad histórica perpetua, separada de su `numero_identificador` (único únicamente entre animales con `estado_actual = 'Activo'`, liberándose al vender en canal) y de su `hierro` (marca descriptiva compartida por múltiples ejemplares de la misma procedencia).
4. **Idempotencia en Sincronización de Campo:**
   * Todo evento capturable sin señal (`registros_ordeno`, `registros_pesaje`, `eventos_sanitarios`, `eventos_reproductivos`) exige una clave `clave_envio_origen` (`UUID v4`, `UNIQUE`) generada en el dispositivo para impedir duplicaciones por reintentos de red.
5. **Auditoría Inmutable (*Append-Only*) y Borrado Lógico:**
   * Los usuarios (`usuarios`) nunca se eliminan físicamente (`activo = FALSE` revoca acceso preservando su autoría histórica). Toda escritura del sistema inserta un registro inmutable en `historial_acciones` con doble marca de tiempo (`fecha_hora_accion` en campo + `fecha_hora_servidor`).

---

## 2. Modelo Entidad-Relación (Diagramas ER con Tipos, Llaves y Cardinalidades)

### 2.1 Mapa Relacional Panorámico (12 Tablas Centrales + 3 Tablas SQLite)

```mermaid
flowchart TD
    CFG["CONFIGURACION_FINCA<br/>(Parámetros Maestros e Hierro)"]
    RAZ["CATALOGO_RAZAS<br/>(Razas Base y Personalizadas)"]
    USR["USUARIOS<br/>(Login, Cargos Libres y RBAC)"]

    ANI["ANIMALES<br/>(Censo • N° ID Único Activo • Hierro • Madre/Padre)"]

    PES["REGISTROS_PESAJE<br/>(Báscula y GDP)"]
    SAN["EVENTOS_SANITARIOS<br/>(Vacunas y Retiros)"]
    REP["EVENTOS_REPRODUCTIVOS<br/>(Preñez, Secado y Partos)"]
    ORD["REGISTROS_ORDENO<br/>(Tanque / Descarte)"]

    VCA["VENTAS_CANAL<br/>(Baja y Libera N° ID)"]
    VLE["VENTAS_LECHE<br/>(Despacho Tanque)"]
    FIN["TRANSACCIONES_FINANCIERAS<br/>(Libro de Caja y Costo/L)"]
    HIS["HISTORIAL_ACCIONES<br/>(Auditoría Inmutable Append-Only)"]

    CPA["SQLite Móvil: CACHE_PADRON_ACTIVO"]
    COL["SQLite Móvil: COLA_ENVIOS_CAMPO (FIFO)"]
    CRR["SQLite Móvil: CACHE_REFERENCIA_RESUMEN"]

    CFG -.->|"prellena hierro/precios"| ANI
    RAZ -->|"1:N clasifica"| ANI
    USR -->|"1:N audita"| HIS

    ANI -->|"1:N pesajes"| PES
    ANI -->|"1:N tratamientos"| SAN
    ANI -->|"1:N ciclo/cría"| REP
    ANI -->|"1:N ordeños"| ORD

    ANI -->|"1:0..1 liquida"| VCA
    ORD -.->|"acumula aptos"| VLE
    VCA -->|"1:0..1 ingreso"| FIN
    VLE -->|"1:0..1 ingreso"| FIN
    USR -->|"1:N registra"| FIN

    CPA -->|"valida sin señal O(1)"| COL
    CRR -.->|"razas e hierro"| COL
```

---

### 2.2 Diagrama ER — Dominio 1: Configuración, Censo Bovino y Producción de Carne

```mermaid
erDiagram
    CONFIGURACION_FINCA {
        int id_config PK "CHECK (=1)"
        varchar_120 nombre_finca "NOT NULL"
        varchar_150 hierro_oficial "NOT NULL"
        varchar_40 proposito_finca "NOT NULL"
        varchar_160 ubicacion "NOT NULL"
        decimal_10_2 capacidad_tanque_litros "NOT NULL, >0"
        decimal_10_2 precio_ref_leche "NOT NULL, >0"
        decimal_10_2 precio_ref_carne_kg "NOT NULL, >0"
        decimal_6_3 meta_gdp_kg_dia "NOT NULL, >0"
        int dias_gestacion_promedio "DEFAULT 283"
        int dias_previos_secado "DEFAULT 60"
        timestamp actualizado_en "NOT NULL"
    }

    CATALOGO_RAZAS {
        varchar_36 id_raza PK
        varchar_80 nombre_raza UK "NOT NULL"
        boolean es_personalizada "DEFAULT FALSE"
        timestamp creado_en "NOT NULL"
    }

    ANIMALES {
        varchar_36 id_animal PK
        varchar_30 numero_identificador "UK parcial en Activos"
        varchar_150 hierro "NOT NULL"
        varchar_80 nombre_alias "NOT NULL"
        varchar_10 sexo "CHECK Hembra|Macho"
        date fecha_nacimiento "NULL"
        varchar_36 id_raza FK "NOT NULL"
        varchar_30 proposito "NOT NULL"
        varchar_40 condicion_fisiologica "NOT NULL"
        boolean esta_prenada "NULL en machos/crías"
        varchar_20 tipo_parto_vaca "NULL"
        varchar_36 id_madre FK "NULL -> ANIMALES"
        varchar_36 id_padre FK "NULL -> ANIMALES"
        decimal_8_2 peso_actual_kg "NOT NULL, >0"
        varchar_25 estado_actual "DEFAULT Activo"
        boolean conflicto_numero_pendiente "DEFAULT FALSE"
        timestamp creado_en "NOT NULL"
    }

    REGISTROS_PESAJE {
        varchar_36 id_pesaje PK
        varchar_36 clave_envio_origen UK "NOT NULL"
        varchar_36 id_animal FK "NOT NULL"
        date fecha_pesaje "NOT NULL"
        decimal_8_2 peso_kg "NOT NULL, >0"
        decimal_8_2 peso_previo_kg "NULL"
        decimal_7_3 gdp_calculada "NULL"
        varchar_36 id_usuario FK "NOT NULL"
        timestamp creado_en "NOT NULL"
    }

    VENTAS_CANAL {
        varchar_36 id_venta_canal PK
        varchar_36 id_animal FK,UK "NOT NULL"
        varchar_30 numero_identificador_liberado "NOT NULL"
        date fecha_venta "NOT NULL"
        varchar_140 destino_matadero "NOT NULL"
        decimal_8_2 peso_vivo_bascula_kg "NOT NULL, >0"
        decimal_10_2 precio_por_kg "NOT NULL, >0"
        decimal_12_2 monto_total "NOT NULL, >=0"
        varchar_36 id_usuario FK "NOT NULL"
        timestamp creado_en "NOT NULL"
    }

    CATALOGO_RAZAS ||--o{ ANIMALES : "clasifica"
    ANIMALES ||--o{ ANIMALES : "madre / padre"
    ANIMALES ||--o{ REGISTROS_PESAJE : "registra pesajes"
    ANIMALES ||--o| VENTAS_CANAL : "desincorpora y libera N°"
```

---

### 2.3 Diagrama ER — Dominio 2: Leche, Sanidad (Retiros) y Reproducción / Partos

```mermaid
erDiagram
    ANIMALES {
        varchar_36 id_animal PK
        varchar_30 numero_identificador "UK parcial"
        varchar_80 nombre_alias
        varchar_40 condicion_fisiologica
        boolean esta_prenada
        varchar_25 estado_actual
    }

    REGISTROS_ORDENO {
        varchar_36 id_ordeno PK
        varchar_36 clave_envio_origen UK "NOT NULL"
        varchar_36 id_animal FK "NOT NULL"
        date fecha_ordeno "NOT NULL"
        varchar_15 jornada "CHECK Manana|Tarde"
        decimal_7_2 litros_medidos "NOT NULL, >0"
        boolean es_apta_tanque "NOT NULL"
        varchar_36 id_usuario FK "NOT NULL"
        timestamp creado_en "NOT NULL"
    }

    EVENTOS_SANITARIOS {
        varchar_36 id_evento_sanitario PK
        varchar_36 clave_envio_origen UK "NOT NULL"
        varchar_36 id_animal FK "NOT NULL"
        date fecha_aplicacion "NOT NULL"
        varchar_40 tipo_evento "NOT NULL"
        varchar_120 producto_aplicado "NOT NULL"
        varchar_160 dosis_observacion "NULL"
        int dias_retiro_leche "DEFAULT 0, >=0"
        int dias_retiro_carne "DEFAULT 0, >=0"
        date fecha_fin_retiro_leche "NOT NULL"
        date fecha_fin_retiro_carne "NOT NULL"
        varchar_36 id_usuario FK "NOT NULL"
        timestamp creado_en "NOT NULL"
    }

    EVENTOS_REPRODUCTIVOS {
        varchar_36 id_evento_reproductivo PK
        varchar_36 clave_envio_origen UK "NOT NULL"
        varchar_36 id_animal_hembra FK "NOT NULL"
        date fecha_evento "NOT NULL"
        varchar_35 tipo_evento "NOT NULL"
        varchar_80 reproductor_referencia "NULL"
        varchar_80 resultado_diagnostico "NOT NULL"
        date fecha_probable_parto "NULL"
        date fecha_probable_secado "NULL"
        varchar_36 id_cria_generada FK "NULL -> ANIMALES"
        varchar_36 id_usuario FK "NOT NULL"
        timestamp creado_en "NOT NULL"
    }

    ANIMALES ||--o{ REGISTROS_ORDENO : "produce leche"
    ANIMALES ||--o{ EVENTOS_SANITARIOS : "recibe tratamiento"
    ANIMALES ||--o{ EVENTOS_REPRODUCTIVOS : "ciclo reproductivo"
    ANIMALES |o--o| EVENTOS_REPRODUCTIVOS : "nace como cria"
```

---

### 2.4 Diagrama ER — Dominio 3: Ventas, Finanzas, Usuarios (RBAC) y Auditoría Inmutable

```mermaid
erDiagram
    USUARIOS {
        varchar_36 id_usuario PK
        varchar_120 nombre_completo "NOT NULL"
        varchar_40 cedula_telefono "NULL"
        varchar_80 cargo_finca "NOT NULL (Texto libre o preset)"
        varchar_100 identificador_acceso UK "NOT NULL"
        varchar_255 credencial_hash "NOT NULL"
        varchar_20 rol "CHECK ADMINISTRADOR|OPERADOR"
        boolean activo "DEFAULT TRUE"
        varchar_36 creado_por_usuario FK "NULL -> USUARIOS"
        timestamp ultimo_acceso_en "NULL"
        timestamp creado_en "NOT NULL"
    }

    VENTAS_LECHE {
        varchar_36 id_venta_leche PK
        date fecha_despacho "NOT NULL"
        varchar_140 comprador_destino "NOT NULL"
        decimal_10_2 litros_despachados "NOT NULL, >0"
        decimal_10_2 precio_por_litro "NOT NULL, >0"
        decimal_12_2 monto_total "NOT NULL, >=0"
        varchar_36 id_usuario FK "NOT NULL"
        timestamp creado_en "NOT NULL"
    }

    VENTAS_CANAL {
        varchar_36 id_venta_canal PK
        varchar_36 id_animal FK,UK "NOT NULL"
        varchar_30 numero_identificador_liberado "NOT NULL"
        decimal_12_2 monto_total "NOT NULL, >=0"
        varchar_36 id_usuario FK "NOT NULL"
    }

    TRANSACCIONES_FINANCIERAS {
        varchar_36 id_transaccion PK
        date fecha_transaccion "NOT NULL"
        varchar_10 tipo_movimiento "CHECK Ingreso|Egreso"
        varchar_60 categoria "NOT NULL"
        decimal_12_2 monto "NOT NULL, >0"
        varchar_220 concepto_detalle "NOT NULL"
        varchar_36 id_venta_leche FK "NULL"
        varchar_36 id_venta_canal FK "NULL"
        varchar_36 id_usuario FK "NOT NULL"
        timestamp creado_en "NOT NULL"
    }

    HISTORIAL_ACCIONES {
        varchar_36 id_historial PK
        varchar_36 id_usuario FK "NOT NULL"
        varchar_20 rol_momento "NOT NULL"
        varchar_40 modulo "NOT NULL"
        varchar_60 tipo_accion "NOT NULL"
        varchar_80 entidad_afectada "NOT NULL"
        varchar_36 id_registro_afectado "NOT NULL"
        text descripcion_cambio "NOT NULL"
        text valores_anteriores "NULL (JSON)"
        text valores_nuevos "NOT NULL (JSON)"
        varchar_25 origen_conectividad "CHECK ONLINE|OFFLINE_SINCRONIZADO"
        timestamp fecha_hora_accion "NOT NULL"
        timestamp fecha_hora_servidor "NOT NULL"
    }

    USUARIOS ||--o{ USUARIOS : "crea cuentas"
    USUARIOS ||--o{ VENTAS_LECHE : "autoriza despacho"
    USUARIOS ||--o{ VENTAS_CANAL : "autoriza liquidacion"
    USUARIOS ||--o{ TRANSACCIONES_FINANCIERAS : "registra asiento"
    USUARIOS ||--o{ HISTORIAL_ACCIONES : "ejecuta accion auditada"
    VENTAS_LECHE ||--o| TRANSACCIONES_FINANCIERAS : "genera ingreso"
    VENTAS_CANAL ||--o| TRANSACCIONES_FINANCIERAS : "genera ingreso"
```

---

### 2.5 Diagrama ER — Base de Datos Local Móvil (SQLite Ligero)

```mermaid
erDiagram
    CACHE_PADRON_ACTIVO {
        text id_animal PK
        text numero_identificador UK "NOT NULL"
        text hierro "NOT NULL"
        text nombre_alias "NOT NULL"
        text sexo "NOT NULL"
        text nombre_raza "NOT NULL"
        text condicion_fisiologica "NOT NULL"
        int esta_prenada "NULL (0|1)"
        real ultimo_peso_kg "NOT NULL"
        text fecha_ultimo_pesaje "NULL (ISO-8601)"
        text retiro_leche_vigente_hasta "NULL (ISO-8601)"
        text retiro_carne_vigente_hasta "NULL (ISO-8601)"
        text sincronizado_en "NOT NULL"
    }

    CACHE_REFERENCIA_RESUMEN {
        text clave_cache PK "CATALOGO_RAZAS|PARAMETROS_CAMPO|ULTIMO_RESUMEN_ADMIN"
        text contenido_json "NOT NULL"
        text actualizado_en "NOT NULL"
    }

    COLA_ENVIOS_CAMPO {
        text clave_envio_origen PK "UUID v4"
        text tipo_operacion "CHECK ORDENO|PESAJE|SANIDAD|REPRODUCCION"
        text endpoint_destino "NOT NULL"
        text payload_json "NOT NULL"
        text fecha_hora_captura "NOT NULL (ISO-8601)"
        text estado_envio "CHECK PENDIENTE|ENVIANDO|REQUIERE_REVISION"
        int reintentos "DEFAULT 0"
        text detalle_error "NULL"
    }

    CACHE_PADRON_ACTIVO ||--o{ COLA_ENVIOS_CAMPO : "valida animal y retiro en corral"
```

---

## 3. Diccionario de Datos: Tipos, Llaves (`PK`/`FK`/`UK`) y Restricciones

### 3.1 Resumen de las 12 Tablas de la Base de Datos Central

| # | Tabla | Llave Primaria (`PK`) | Llaves Foráneas (`FK`) | Llaves Únicas (`UK`) y Restricciones Clave | Modo de Escritura |
| :---: | :--- | :--- | :--- | :--- | :--- |
| **1** | `configuracion_finca` | `id_config` (`INTEGER`) | — | `CHECK (id_config = 1)`; capacidades y precios `> 0`. | Online (`Admin`) |
| **2** | `usuarios` | `id_usuario` (`VARCHAR(36)`) | `creado_por_usuario -> usuarios` | `UK(identificador_acceso)`; `rol IN ('ADMINISTRADOR','OPERADOR')`; `cargo_finca` acepta texto libre o predefinido; sin `DELETE` físico (`activo = FALSE`). | Online (`Admin`) |
| **3** | `catalogo_razas` | `id_raza` (`VARCHAR(36)`) | — | `UK(nombre_raza)` | Online (`Admin`) |
| **4** | `animales` | `id_animal` (`VARCHAR(36)`) | `id_raza -> catalogo_razas`<br>`id_madre -> animales`<br>`id_padre -> animales` | **UK parcial** en `numero_identificador` cuando `estado_actual = 'Activo' AND conflicto_numero_pendiente = FALSE`; `sexo IN ('Hembra','Macho')`; `peso_actual_kg > 0`; `id_madre <> id_animal`; `id_padre <> id_animal`. | Online (`Admin`) + Parto (`Campo`) |
| **5** | `registros_pesaje` | `id_pesaje` (`VARCHAR(36)`) | `id_animal -> animales`<br>`id_usuario -> usuarios` | `UK(clave_envio_origen)`; `peso_kg > 0`. | Online / Cola Offline |
| **6** | `registros_ordeno` | `id_ordeno` (`VARCHAR(36)`) | `id_animal -> animales`<br>`id_usuario -> usuarios` | `UK(clave_envio_origen)`; `jornada IN ('Manana','Tarde')`; `litros_medidos > 0`. | Online / Cola Offline |
| **7** | `eventos_sanitarios` | `id_evento_sanitario` (`VARCHAR(36)`) | `id_animal -> animales`<br>`id_usuario -> usuarios` | `UK(clave_envio_origen)`; `dias_retiro_leche >= 0`; `dias_retiro_carne >= 0`; `fecha_fin_retiro_* >= fecha_aplicacion`. | Online / Cola Offline |
| **8** | `eventos_reproductivos` | `id_evento_reproductivo` (`VARCHAR(36)`) | `id_animal_hembra -> animales`<br>`id_cria_generada -> animales`<br>`id_usuario -> usuarios` | `UK(clave_envio_origen)`; `tipo_evento IN ('Celo','Inseminacion_Monta','Diagnostico_Prenez','Secado','Parto','Aborto')`. | Online / Cola Offline |
| **9** | `ventas_leche` | `id_venta_leche` (`VARCHAR(36)`) | `id_usuario -> usuarios` | `litros_despachados > 0`; `precio_por_litro > 0`; `monto_total >= 0`. | Online (`Admin`) |
| **10** | `ventas_canal` | `id_venta_canal` (`VARCHAR(36)`) | `id_animal -> animales`<br>`id_usuario -> usuarios` | `UK(id_animal)` (un animal solo puede beneficiarse una vez); `peso_vivo_bascula_kg > 0`; `precio_por_kg > 0`. | Online (`Admin`) |
| **11** | `transacciones_financieras` | `id_transaccion` (`VARCHAR(36)`) | `id_venta_leche -> ventas_leche`<br>`id_venta_canal -> ventas_canal`<br>`id_usuario -> usuarios` | `tipo_movimiento IN ('Ingreso','Egreso')`; `monto > 0`. | Online (`Admin`) |
| **12** | `historial_acciones` | `id_historial` (`VARCHAR(36)`) | `id_usuario -> usuarios` | `origen_conectividad IN ('ONLINE','OFFLINE_SINCRONIZADO')`; tabla estrictamente **append-only** (sin `UPDATE`/`DELETE`). | Automática en Servidor |

### 3.2 Reglas de Integridad de Negocio a Nivel de Datos

* **R1 — Exclusividad de Preñez (`animales.esta_prenada`):** Si `sexo = 'Macho'` o `condicion_fisiologica IN ('Becerro','Becerra','Maute','Mauta')`, entonces `esta_prenada` debe ser `NULL`. Si `condicion_fisiologica IN ('Vaca escotera','Vaca seca')`, `esta_prenada` debe ser `TRUE`.
* **R2 — No Autorreferencia Genealógica:** `CHECK (id_madre IS NULL OR id_madre <> id_animal)` y `CHECK (id_padre IS NULL OR id_padre <> id_animal)`.
* **R3 — Inocuidad Láctea (`registros_ordeno.es_apta_tanque`):** Al insertar un ordeño, el servidor consulta `eventos_sanitarios` para `id_animal`; si existe algún registro con `fecha_fin_retiro_leche >= fecha_ordeno`, fuerza `es_apta_tanque = FALSE` (Descarte).
* **R4 — Bloqueo de Beneficio en Canal (`ventas_canal`):** Antes de insertar en `ventas_canal`, el servidor verifica que no exista ningún registro en `eventos_sanitarios` con `fecha_fin_retiro_carne >= fecha_venta`. Si existe, rechaza la transacción (`HTTP 422`).
* **R5 — Liberación del N° Identificador:** Al confirmar una fila en `ventas_canal`, en la misma transacción ACID se ejecuta `UPDATE animales SET estado_actual = 'Vendido_Canal' WHERE id_animal = ...`, lo cual libera automáticamente `numero_identificador` en el índice único parcial `idx_animales_numero_activo`.
* **R6 — Cargo Personalizable en Finca (`usuarios.cargo_finca`):** Columna `VARCHAR(80) NOT NULL` sin `CHECK` restrictivo, permitiendo elegir un cargo sugerido (*Ordeñador*, *Corralero*, *Inseminador*, *Veterinario*, *Caporal*) o escribir cualquier cargo personalizado de la finca.

---

## 4. Catálogo de Índices y Restricciones de Integridad + DDL SQL Completo

### 4.1 Catálogo de Índices de Rendimiento y Unicidad

| Nombre del Índice | Tabla | Columnas / Filtro | Tipo | Propósito y Consulta Optimizada |
| :--- | :--- | :--- | :--- | :--- |
| `idx_animales_numero_activo` | `animales` | `(numero_identificador) WHERE estado_actual = 'Activo' AND conflicto_numero_pendiente = FALSE` | **Único Parcial** | Garantiza unicidad del N° Identificador en activos y permite reutilizar números de animales ya vendidos en canal. |
| `idx_animales_estado_condicion` | `animales` | `(estado_actual, condicion_fisiologica)` | **Compuesto (B-Tree)** | Acelera filtros del Censo y conteos del Resumen Ejecutivo del Administrador. |
| `idx_animales_genealogia` | `animales` | `(id_madre, id_padre)` | **Compuesto (B-Tree)** | Consulta rápida de descendencia (hijos de una vaca o toro) y validación de consanguinidad. |
| `idx_ordeno_animal_fecha` | `registros_ordeno` | `(id_animal, fecha_ordeno DESC)` | **Compuesto (B-Tree)** | Curvas de lactancia por vaca y consulta de últimos ordeños. |
| `idx_ordeno_apta_fecha` | `registros_ordeno` | `(es_apta_tanque, fecha_ordeno DESC)` | **Compuesto (B-Tree)** | Cálculo rápido del saldo disponible en tanque (`SUM(litros_medidos) WHERE es_apta_tanque = TRUE`). |
| `idx_pesaje_animal_fecha` | `registros_pesaje` | `(id_animal, fecha_pesaje DESC)` | **Compuesto (B-Tree)** | Recuperación instantánea del último peso previo para calcular `GDP`. |
| `idx_sanidad_retiros_vigentes` | `eventos_sanitarios` | `(id_animal, fecha_fin_retiro_leche DESC, fecha_fin_retiro_carne DESC)` | **Compuesto (B-Tree)** | Verificación inmediata de cuarentenas activas en ordeño y venta en canal. |
| `idx_repro_hembra_fecha` | `eventos_reproductivos` | `(id_animal_hembra, fecha_evento DESC)` | **Compuesto (B-Tree)** | Historial reproductivo y alertas de secado / parto próximo. |
| `idx_finanzas_fecha_tipo` | `transacciones_financieras` | `(fecha_transaccion DESC, tipo_movimiento)` | **Compuesto (B-Tree)** | Balance de caja por periodo y cálculo de costo directo por litro (`$/L`). |
| `idx_historial_fecha` | `historial_acciones` | `(fecha_hora_accion DESC)` | **B-Tree** | Listado cronológico inverso en la Bitácora de Auditoría. |
| `idx_historial_modulo_rol` | `historial_acciones` | `(modulo, rol_momento, origen_conectividad)` | **Compuesto (B-Tree)** | Filtros combinados de auditoría (Rol, Módulo y Online vs. Offline sincronizado). |
| `idx_cache_numero` *(SQLite)* | `cache_padron_activo` | `(numero_identificador)` | **Único (SQLite)** | Búsqueda instantánea (`< 5 ms`) en corral sin internet. |
| `idx_cola_orden_fifo` *(SQLite)* | `cola_envios_campo` | `(estado_envio, fecha_hora_captura ASC)` | **Compuesto (SQLite)** | Despacho estricto en orden cronológico `FIFO` al reconectar. |

---

### 4.2 DDL SQL Estándar — Base de Datos Relacional Central (12 Tablas + Índices)

```sql
-- ============================================================================
-- FINCACONTROL — DDL BASE DE DATOS RELACIONAL CENTRAL (12 TABLAS + ÍNDICES)
-- ============================================================================

CREATE TABLE configuracion_finca (
    id_config INTEGER PRIMARY KEY CHECK (id_config = 1),
    nombre_finca VARCHAR(120) NOT NULL,
    hierro_oficial VARCHAR(150) NOT NULL,
    proposito_finca VARCHAR(40) NOT NULL
        CHECK (proposito_finca IN ('Doble Propósito', 'Lechería Especializada', 'Cría y Ceba')),
    ubicacion VARCHAR(160) NOT NULL,
    capacidad_tanque_litros DECIMAL(10,2) NOT NULL CHECK (capacidad_tanque_litros > 0),
    precio_ref_leche DECIMAL(10,2) NOT NULL CHECK (precio_ref_leche > 0),
    precio_ref_carne_kg DECIMAL(10,2) NOT NULL CHECK (precio_ref_carne_kg > 0),
    meta_gdp_kg_dia DECIMAL(6,3) NOT NULL CHECK (meta_gdp_kg_dia > 0),
    dias_gestacion_promedio INTEGER NOT NULL DEFAULT 283 CHECK (dias_gestacion_promedio BETWEEN 260 AND 310),
    dias_previos_secado INTEGER NOT NULL DEFAULT 60 CHECK (dias_previos_secado BETWEEN 30 AND 90),
    actualizado_en TIMESTAMP NOT NULL
);

CREATE TABLE usuarios (
    id_usuario VARCHAR(36) PRIMARY KEY,
    nombre_completo VARCHAR(120) NOT NULL,
    cedula_telefono VARCHAR(40),
    cargo_finca VARCHAR(80) NOT NULL, -- Admite cargos predeterminados o texto libre personalizado
    identificador_acceso VARCHAR(100) NOT NULL UNIQUE,
    credencial_hash VARCHAR(255) NOT NULL,
    rol VARCHAR(20) NOT NULL CHECK (rol IN ('ADMINISTRADOR', 'OPERADOR')),
    activo BOOLEAN NOT NULL DEFAULT TRUE,
    creado_por_usuario VARCHAR(36) REFERENCES usuarios(id_usuario),
    ultimo_acceso_en TIMESTAMP,
    creado_en TIMESTAMP NOT NULL
);

CREATE TABLE catalogo_razas (
    id_raza VARCHAR(36) PRIMARY KEY,
    nombre_raza VARCHAR(80) NOT NULL UNIQUE,
    es_personalizada BOOLEAN NOT NULL DEFAULT FALSE,
    creado_en TIMESTAMP NOT NULL
);

CREATE TABLE animales (
    id_animal VARCHAR(36) PRIMARY KEY,
    numero_identificador VARCHAR(30) NOT NULL,
    hierro VARCHAR(150) NOT NULL,
    nombre_alias VARCHAR(80) NOT NULL,
    sexo VARCHAR(10) NOT NULL CHECK (sexo IN ('Hembra', 'Macho')),
    fecha_nacimiento DATE,
    id_raza VARCHAR(36) NOT NULL REFERENCES catalogo_razas(id_raza),
    proposito VARCHAR(30) NOT NULL CHECK (proposito IN ('Doble Propósito', 'Leche', 'Carne / Ceba')),
    condicion_fisiologica VARCHAR(40) NOT NULL CHECK (
        condicion_fisiologica IN (
            'Becerro', 'Becerra', 'Maute', 'Mauta',
            'Novillo / Torete', 'Novilla de vientre', 'Toro Reproductor',
            'Vaca parida', 'Vaca escotera', 'Vaca seca'
        )
    ),
    esta_prenada BOOLEAN,
    tipo_parto_vaca VARCHAR(20) CHECK (tipo_parto_vaca IS NULL OR tipo_parto_vaca IN ('Primípara', 'Multípara')),
    id_madre VARCHAR(36) REFERENCES animales(id_animal),
    id_padre VARCHAR(36) REFERENCES animales(id_animal),
    peso_actual_kg DECIMAL(8,2) NOT NULL CHECK (peso_actual_kg > 0),
    estado_actual VARCHAR(25) NOT NULL DEFAULT 'Activo'
        CHECK (estado_actual IN ('Activo', 'Vendido_Canal', 'Muerto', 'Descarte')),
    conflicto_numero_pendiente BOOLEAN NOT NULL DEFAULT FALSE,
    creado_en TIMESTAMP NOT NULL,
    CHECK (id_madre IS NULL OR id_madre <> id_animal),
    CHECK (id_padre IS NULL OR id_padre <> id_animal),
    CHECK (sexo <> 'Macho' OR esta_prenada IS NULL)
);

CREATE UNIQUE INDEX idx_animales_numero_activo
    ON animales (numero_identificador)
    WHERE estado_actual = 'Activo' AND conflicto_numero_pendiente = FALSE;
CREATE INDEX idx_animales_estado_condicion ON animales (estado_actual, condicion_fisiologica);
CREATE INDEX idx_animales_genealogia ON animales (id_madre, id_padre);

CREATE TABLE registros_pesaje (
    id_pesaje VARCHAR(36) PRIMARY KEY,
    clave_envio_origen VARCHAR(36) NOT NULL UNIQUE,
    id_animal VARCHAR(36) NOT NULL REFERENCES animales(id_animal),
    fecha_pesaje DATE NOT NULL,
    peso_kg DECIMAL(8,2) NOT NULL CHECK (peso_kg > 0),
    peso_previo_kg DECIMAL(8,2) CHECK (peso_previo_kg IS NULL OR peso_previo_kg > 0),
    gdp_calculada DECIMAL(7,3),
    id_usuario VARCHAR(36) NOT NULL REFERENCES usuarios(id_usuario),
    creado_en TIMESTAMP NOT NULL
);
CREATE INDEX idx_pesaje_animal_fecha ON registros_pesaje (id_animal, fecha_pesaje DESC);

CREATE TABLE registros_ordeno (
    id_ordeno VARCHAR(36) PRIMARY KEY,
    clave_envio_origen VARCHAR(36) NOT NULL UNIQUE,
    id_animal VARCHAR(36) NOT NULL REFERENCES animales(id_animal),
    fecha_ordeno DATE NOT NULL,
    jornada VARCHAR(15) NOT NULL CHECK (jornada IN ('Manana', 'Tarde')),
    litros_medidos DECIMAL(7,2) NOT NULL CHECK (litros_medidos > 0),
    es_apta_tanque BOOLEAN NOT NULL,
    id_usuario VARCHAR(36) NOT NULL REFERENCES usuarios(id_usuario),
    creado_en TIMESTAMP NOT NULL
);
CREATE INDEX idx_ordeno_animal_fecha ON registros_ordeno (id_animal, fecha_ordeno DESC);
CREATE INDEX idx_ordeno_apta_fecha ON registros_ordeno (es_apta_tanque, fecha_ordeno DESC);

CREATE TABLE eventos_sanitarios (
    id_evento_sanitario VARCHAR(36) PRIMARY KEY,
    clave_envio_origen VARCHAR(36) NOT NULL UNIQUE,
    id_animal VARCHAR(36) NOT NULL REFERENCES animales(id_animal),
    fecha_aplicacion DATE NOT NULL,
    tipo_evento VARCHAR(40) NOT NULL,
    producto_aplicado VARCHAR(120) NOT NULL,
    dosis_observacion VARCHAR(160),
    dias_retiro_leche INTEGER NOT NULL DEFAULT 0 CHECK (dias_retiro_leche >= 0),
    dias_retiro_carne INTEGER NOT NULL DEFAULT 0 CHECK (dias_retiro_carne >= 0),
    fecha_fin_retiro_leche DATE NOT NULL,
    fecha_fin_retiro_carne DATE NOT NULL,
    id_usuario VARCHAR(36) NOT NULL REFERENCES usuarios(id_usuario),
    creado_en TIMESTAMP NOT NULL,
    CHECK (fecha_fin_retiro_leche >= fecha_aplicacion),
    CHECK (fecha_fin_retiro_carne >= fecha_aplicacion)
);
CREATE INDEX idx_sanidad_retiros_vigentes
    ON eventos_sanitarios (id_animal, fecha_fin_retiro_leche DESC, fecha_fin_retiro_carne DESC);

CREATE TABLE eventos_reproductivos (
    id_evento_reproductivo VARCHAR(36) PRIMARY KEY,
    clave_envio_origen VARCHAR(36) NOT NULL UNIQUE,
    id_animal_hembra VARCHAR(36) NOT NULL REFERENCES animales(id_animal),
    fecha_evento DATE NOT NULL,
    tipo_evento VARCHAR(35) NOT NULL
        CHECK (tipo_evento IN ('Celo', 'Inseminacion_Monta', 'Diagnostico_Prenez', 'Secado', 'Parto', 'Aborto')),
    reproductor_referencia VARCHAR(80),
    resultado_diagnostico VARCHAR(80) NOT NULL,
    fecha_probable_parto DATE,
    fecha_probable_secado DATE,
    id_cria_generada VARCHAR(36) REFERENCES animales(id_animal),
    id_usuario VARCHAR(36) NOT NULL REFERENCES usuarios(id_usuario),
    creado_en TIMESTAMP NOT NULL
);
CREATE INDEX idx_repro_hembra_fecha ON eventos_reproductivos (id_animal_hembra, fecha_evento DESC);

CREATE TABLE ventas_leche (
    id_venta_leche VARCHAR(36) PRIMARY KEY,
    fecha_despacho DATE NOT NULL,
    comprador_destino VARCHAR(140) NOT NULL,
    litros_despachados DECIMAL(10,2) NOT NULL CHECK (litros_despachados > 0),
    precio_por_litro DECIMAL(10,2) NOT NULL CHECK (precio_por_litro > 0),
    monto_total DECIMAL(12,2) NOT NULL CHECK (monto_total >= 0),
    id_usuario VARCHAR(36) NOT NULL REFERENCES usuarios(id_usuario),
    creado_en TIMESTAMP NOT NULL
);

CREATE TABLE ventas_canal (
    id_venta_canal VARCHAR(36) PRIMARY KEY,
    id_animal VARCHAR(36) NOT NULL UNIQUE REFERENCES animales(id_animal),
    numero_identificador_liberado VARCHAR(30) NOT NULL,
    fecha_venta DATE NOT NULL,
    destino_matadero VARCHAR(140) NOT NULL,
    peso_vivo_bascula_kg DECIMAL(8,2) NOT NULL CHECK (peso_vivo_bascula_kg > 0),
    precio_por_kg DECIMAL(10,2) NOT NULL CHECK (precio_por_kg > 0),
    monto_total DECIMAL(12,2) NOT NULL CHECK (monto_total >= 0),
    id_usuario VARCHAR(36) NOT NULL REFERENCES usuarios(id_usuario),
    creado_en TIMESTAMP NOT NULL
);

CREATE TABLE transacciones_financieras (
    id_transaccion VARCHAR(36) PRIMARY KEY,
    fecha_transaccion DATE NOT NULL,
    tipo_movimiento VARCHAR(10) NOT NULL CHECK (tipo_movimiento IN ('Ingreso', 'Egreso')),
    categoria VARCHAR(60) NOT NULL,
    monto DECIMAL(12,2) NOT NULL CHECK (monto > 0),
    concepto_detalle VARCHAR(220) NOT NULL,
    id_venta_leche VARCHAR(36) REFERENCES ventas_leche(id_venta_leche),
    id_venta_canal VARCHAR(36) REFERENCES ventas_canal(id_venta_canal),
    id_usuario VARCHAR(36) NOT NULL REFERENCES usuarios(id_usuario),
    creado_en TIMESTAMP NOT NULL
);
CREATE INDEX idx_finanzas_fecha_tipo ON transacciones_financieras (fecha_transaccion DESC, tipo_movimiento);

CREATE TABLE historial_acciones (
    id_historial VARCHAR(36) PRIMARY KEY,
    id_usuario VARCHAR(36) NOT NULL REFERENCES usuarios(id_usuario),
    rol_momento VARCHAR(20) NOT NULL CHECK (rol_momento IN ('ADMINISTRADOR', 'OPERADOR')),
    modulo VARCHAR(40) NOT NULL,
    tipo_accion VARCHAR(60) NOT NULL,
    entidad_afectada VARCHAR(80) NOT NULL,
    id_registro_afectado VARCHAR(36) NOT NULL,
    descripcion_cambio TEXT NOT NULL,
    valores_anteriores TEXT,
    valores_nuevos TEXT NOT NULL,
    origen_conectividad VARCHAR(25) NOT NULL
        CHECK (origen_conectividad IN ('ONLINE', 'OFFLINE_SINCRONIZADO')),
    fecha_hora_accion TIMESTAMP NOT NULL,
    fecha_hora_servidor TIMESTAMP NOT NULL
);
CREATE INDEX idx_historial_fecha ON historial_acciones (fecha_hora_accion DESC);
CREATE INDEX idx_historial_modulo_rol ON historial_acciones (modulo, rol_momento, origen_conectividad);
```

---

### 4.3 DDL SQLite 3 — Almacenamiento Local Ligero del Móvil (3 Tablas + Índices)

```sql
-- ============================================================================
-- FINCACONTROL — DDL SQLITE LOCAL EN DISPOSITIVO ANDROID (3 TABLAS)
-- ============================================================================

CREATE TABLE cache_padron_activo (
    id_animal TEXT PRIMARY KEY,
    numero_identificador TEXT NOT NULL UNIQUE,
    hierro TEXT NOT NULL,
    nombre_alias TEXT NOT NULL,
    sexo TEXT NOT NULL CHECK (sexo IN ('Hembra', 'Macho')),
    nombre_raza TEXT NOT NULL,
    condicion_fisiologica TEXT NOT NULL,
    esta_prenada INTEGER CHECK (esta_prenada IS NULL OR esta_prenada IN (0, 1)),
    ultimo_peso_kg REAL NOT NULL CHECK (ultimo_peso_kg > 0),
    fecha_ultimo_pesaje TEXT,
    retiro_leche_vigente_hasta TEXT,
    retiro_carne_vigente_hasta TEXT,
    sincronizado_en TEXT NOT NULL
);
CREATE INDEX idx_cache_numero ON cache_padron_activo (numero_identificador);

CREATE TABLE cache_referencia_resumen (
    clave_cache TEXT PRIMARY KEY, -- 'CATALOGO_RAZAS' | 'PARAMETROS_CAMPO' | 'ULTIMO_RESUMEN_ADMIN'
    contenido_json TEXT NOT NULL,
    actualizado_en TEXT NOT NULL
);

CREATE TABLE cola_envios_campo (
    clave_envio_origen TEXT PRIMARY KEY, -- UUID v4 de idempotencia
    tipo_operacion TEXT NOT NULL CHECK (tipo_operacion IN ('ORDENO', 'PESAJE', 'SANIDAD', 'REPRODUCCION')),
    endpoint_destino TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    fecha_hora_captura TEXT NOT NULL,
    estado_envio TEXT NOT NULL DEFAULT 'PENDIENTE'
        CHECK (estado_envio IN ('PENDIENTE', 'ENVIANDO', 'REQUIERE_REVISION')),
    reintentos INTEGER NOT NULL DEFAULT 0 CHECK (reintentos >= 0),
    detalle_error TEXT
);
CREATE INDEX idx_cola_orden_fifo ON cola_envios_campo (estado_envio, fecha_hora_captura ASC);
```

---

## 5. Estructuras de Datos en Memoria y Diseño Algorítmico (Aplicación Flutter / Dart)

Para garantizar fluidez a 60 fps en teléfonos Android de gama media/baja bajo condiciones de corral (sin internet), la capa de lógica de negocio en **Flutter (Dart 3+)** proyecta los registros de SQLite y de la API REST sobre **estructuras de datos en memoria** seleccionadas según su complejidad algorítmica.

### 5.1 Matriz de Estructuras de Datos en Memoria y Complejidad

| Caso de Uso en FincaControl | Estructura de Datos (Dart) | Clave / Organización | Complejidad Temporal | Justificación Técnica |
| :--- | :--- | :--- | :--- | :--- |
| **Buscador instantáneo en corral** (por N° Identificador) | **Tabla Hash** (`Map<String, AnimalCache>`) | `numeroIdentificador` ➔ `AnimalCache` | Búsqueda: `O(1)`<br>Actualización: `O(1)` | Permite validar en `< 1 ms` la ficha de una vaca o novillo mientras pasa por la manga o vaquera. |
| **Semáforo sanitario de retiro activo** (Ordeño y Venta en Canal) | **Conjunto Hash** (`Set<String>`) (`retiroLecheIds`, `retiroCarneIds`) | `idAnimal` / `numeroIdentificador` | Consulta `contains()`: `O(1)` | Dispara alertas rojas de bloqueo inmediato en el formulario de ordeño o venta sin recorrer listas. |
| **Buzón de envíos Offline de campo** | **Cola FIFO** (`Queue<OperacionColaCampo>` de `dart:collection`) respaldada en `cola_envios_campo` | Orden estricto por `fechaHoraCaptura ASC` | `addLast()`: `O(1)`<br>`removeFirst()`: `O(1)` | Garantiza causalidad cronológica: un *Parto* o un *Tratamiento* capturado a las 06:00 AM se procesa antes que un *Ordeño* de las 03:00 PM. |
| **Árbol Genealógico y detección de consanguinidad** | **Grafo Acíclico Dirigido (DAG)** representado por lista de adyacencia (`Map<String, NodoGenealogico>`) | `idAnimal` ➔ `{idMadre, idPadre, hijosIds}` | Recorrido de `k` generaciones (BFS/DFS): `O(V + E)` (típico `≤ 14` nodos en 3 generaciones) | Previene cruces endogámicos (hija × padre, medios hermanos) al registrar una monta o inseminación. |
| **Series temporales productivas** (Curva de lactancia y GDP) | **Lista Ordenada** (`List<RegistroPesaje>`, `List<RegistroOrdeno>`) | Orden cronológico por fecha (`DESC` en UI, `ASC` en gráficos) | Último registro: `O(1)`<br>Cálculo GDP: `O(1)`<br>Agregación periodo: `O(n)` | Ideal para renderizar gráficos de tendencia de litros/día, calcular `GDP` contra el peso inmediato anterior y paginar la bitácora. |
| **Filtros combinados del Censo y Bitácora** | **Índices invertidos ligeros / Listas filtrables** (`Map<CondicionFisiologica, List<AnimalCache>>`) | Agrupación por etapa fisiológica / módulo | Agrupación inicial: `O(n)`<br>Filtro por chip: `O(1)` | Al tocar chips rápidos (*Vacas Paridas*, *Preñadas*, *En Retiro*), responde instantáneamente sin recomputar todo el padrón. |
| **Catálogo dinámico de razas** | **Lista ordenada sin duplicados** (`LinkedHashSet<String>` / `List<Raza>`) | `nombreRaza` normalizado | Inserción/verificación: `O(1)` | Evita duplicados al crear razas personalizadas y conserva orden de presentación en selectores. |

---

### 5.2 Enumeraciones Cerradas (`enum`) y Tipos de Dominio

```dart
enum RolUsuario { administrador, operador }

enum SexoBovino { hembra, macho }

enum PropositoHato { dobleProposito, leche, carneCeba }

enum CondicionFisiologica {
  becerro,
  becerra,
  maute,
  mauta,
  novilloTorete,
  novillaVientre,
  toroReproductor,
  vacaParida,
  vacaEscotera,
  vacaSeca,
}

enum EstadoAnimal { activo, vendidoCanal, muerto, descarte }

enum JornadaOrdeno { manana, tarde }

enum TipoEventoReproductivo {
  celo,
  inseminacionMonta,
  diagnosticoPrenez,
  secado,
  parto,
  aborto,
}

enum TipoOperacionOffline { ordeno, pesaje, sanidad, reproduccion }

enum EstadoEnvioCola { pendiente, enviando, requiereRevision }

enum OrigenConectividad { online, offlineSincronizado }
```

---

### 5.3 Estructuras de Modelos de Dominio (Clases Dart)

```dart
/// Sesión autenticada y usuario del sistema (Tabla: usuarios)
class UsuarioSistema {
  final String idUsuario;
  final String nombreCompleto;
  final String? cedulaTelefono;
  final String cargoFinca; // Texto libre o predefinido
  final String identificadorAcceso;
  final RolUsuario rol;
  final bool activo;
  final DateTime? ultimoAccesoEn;

  const UsuarioSistema({
    required this.idUsuario,
    required this.nombreCompleto,
    this.cedulaTelefono,
    required this.cargoFinca,
    required this.identificadorAcceso,
    required this.rol,
    required this.activo,
    this.ultimoAccesoEn,
  });
}

/// Ficha ligera en caché local y tabla hash de corral (Tabla SQLite: cache_padron_activo)
class AnimalCache {
  final String idAnimal;
  final String numeroIdentificador;
  final String hierro;
  final String nombreAlias;
  final SexoBovino sexo;
  final String nombreRaza;
  final CondicionFisiologica condicionFisiologica;
  final bool? estaPrenada; // null si es macho o cría
  final double ultimoPesoKg;
  final DateTime? fechaUltimoPesaje;
  final DateTime? retiroLecheVigenteHasta;
  final DateTime? retiroCarneVigenteHasta;

  const AnimalCache({
    required this.idAnimal,
    required this.numeroIdentificador,
    required this.hierro,
    required this.nombreAlias,
    required this.sexo,
    required this.nombreRaza,
    required this.condicionFisiologica,
    this.estaPrenada,
    required this.ultimoPesoKg,
    this.fechaUltimoPesaje,
    this.retiroLecheVigenteHasta,
    this.retiroCarneVigenteHasta,
  });

  bool enRetiroLeche(DateTime hoy) =>
      retiroLecheVigenteHasta != null && !hoy.isAfter(retiroLecheVigenteHasta!);

  bool enRetiroCarne(DateTime hoy) =>
      retiroCarneVigenteHasta != null && !hoy.isAfter(retiroCarneVigenteHasta!);
}

/// Elemento de la Cola FIFO Outbox (Tabla SQLite: cola_envios_campo)
class OperacionColaCampo {
  final String claveEnvioOrigen; // UUID v4 (Idempotencia)
  final TipoOperacionOffline tipoOperacion;
  final String endpointDestino;
  final Map<String, dynamic> payloadJson;
  final DateTime fechaHoraCaptura;
  final EstadoEnvioCola estadoEnvio;
  final int reintentos;
  final String? detalleError;

  const OperacionColaCampo({
    required this.claveEnvioOrigen,
    required this.tipoOperacion,
    required this.endpointDestino,
    required this.payloadJson,
    required this.fechaHoraCaptura,
    this.estadoEnvio = EstadoEnvioCola.pendiente,
    this.reintentos = 0,
    this.detalleError,
  });
}

/// Nodo del Grafo Acíclico Dirigido (DAG) para genealogía y control de consanguinidad
class NodoGenealogico {
  final String idAnimal;
  final String numeroIdentificador;
  final String? idMadre;
  final String? idPadre;
  final List<String> hijosIds;

  const NodoGenealogico({
    required this.idAnimal,
    required this.numeroIdentificador,
    this.idMadre,
    this.idPadre,
    this.hijosIds = const [],
  });
}
```

---

### 5.4 Contratos de Intercambio JSON (DTOs REST `/api/v1` y `payload_json` Offline)

#### A. Autenticación (`POST /api/v1/auth/login`)
```json
// Request
{
  "identificador_acceso": "cperez",
  "credencial": "2026"
}

// Response 200 OK
{
  "token": "eyJhbGciOiJIUzI1NiIs...",
  "usuario": {
    "id_usuario": "usr-002",
    "nombre_completo": "Carlos Pérez",
    "cargo_finca": "Ordeñador (Vaquera)",
    "rol": "OPERADOR",
    "activo": true
  }
}
```

#### B. Payloads de la Cola Offline FIFO (`cola_envios_campo.payload_json`)

1. **`ORDENO` ➔ `POST /api/v1/campo/ordenos`**
```json
{
  "clave_envio_origen": "550e8400-e29b-41d4-a716-446655440001",
  "id_animal": "ani-042",
  "fecha_ordeno": "2026-11-22",
  "jornada": "Manana",
  "litros_medidos": 14.5,
  "fecha_hora_captura": "2026-11-22T05:42:10-04:00"
}
```

2. **`PESAJE` ➔ `POST /api/v1/campo/pesajes`**
```json
{
  "clave_envio_origen": "550e8400-e29b-41d4-a716-446655440002",
  "id_animal": "ani-201",
  "fecha_pesaje": "2026-11-22",
  "peso_kg": 378.5,
  "fecha_hora_captura": "2026-11-22T08:15:00-04:00"
}
```

3. **`SANIDAD` ➔ `POST /api/v1/campo/sanidad`**
```json
{
  "clave_envio_origen": "550e8400-e29b-41d4-a716-446655440003",
  "id_animal": "ani-104",
  "fecha_aplicacion": "2026-11-22",
  "tipo_evento": "Tratamiento Antibiótico",
  "producto_aplicado": "Oxitetraciclina L.A.",
  "dosis_observacion": "15 ml IM",
  "dias_retiro_leche": 5,
  "dias_retiro_carne": 28,
  "fecha_hora_captura": "2026-11-22T09:05:30-04:00"
}
```

4. **`REPRODUCCION` (Caso Parto con Alta Automática de Cría) ➔ `POST /api/v1/campo/reproduccion`**
```json
{
  "clave_envio_origen": "550e8400-e29b-41d4-a716-446655440004",
  "id_animal_hembra": "ani-078",
  "fecha_evento": "2026-11-22",
  "tipo_evento": "Parto",
  "resultado_diagnostico": "Parto Normal",
  "datos_cria": {
    "numero_identificador": "116",
    "hierro": "Hda. La Esperanza (Iniciales HE)",
    "nombre_alias": "Estrellita",
    "sexo": "Hembra",
    "id_raza": "raz-carora-f1",
    "peso_nacer_kg": 34.0
  },
  "fecha_hora_captura": "2026-11-22T10:20:00-04:00"
}
```

---

### 5.5 Flujo Completo de Datos (Formulario ➔ Memoria ➔ SQLite ➔ API ➔ BD Central)

```mermaid
sequenceDiagram
    participant UI as Formulario Flutter (Android)
    participant MEM as Estructuras en Memoria (Map / Set / Queue)
    participant SQL as SQLite Móvil (3 Tablas)
    participant API as API REST (/api/v1)
    participant DB as BD Relacional Central (12 Tablas)

    UI->>MEM: 1. Busca N° ID en Map<String, AnimalCache> O(1)
    MEM-->>UI: Valida retiro en Set<String> (alerta roja si aplica)
    UI->>MEM: 2. Genera UUID clave_envio_origen y encola en Queue FIFO
    MEM->>SQL: 3. Persiste en cola_envios_campo (estado = PENDIENTE)
    alt Hay conexión a Internet
        MEM->>API: 4a. Despacha FIFO (POST /api/v1/campo/...)
        API->>DB: 5. Transacción ACID + inserción en historial_acciones
        DB-->>API: 201 Created (o 200 OK si UUID ya procesado)
        API-->>SQL: 6. Elimina de cola_envios_campo y refresca cache_padron_activo
    else Sin señal en campo
        SQL-->>UI: 4b. Confirmación local inmediata (se sincroniza al reconectar)
    end
```
