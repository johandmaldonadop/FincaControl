---
name: fincacontrol-produccion-ganadera
description: >-
  Use this skill when developing, testing, or calculating metrics related to milk production
  (daily milking logs, batch entries, available milking cows), cattle physiological stages
  (normalized 10 stages without Vaca seca / Novilla de vientre, adding Toro), automatic weight-based
  stage transitions (e.g. Mauta > 300 kg -> Novilla), farm lots (Lotes / Ubicar lote), custom
  breed catalogs, and beef cattle growth (periodic weighing, Daily Weight Gain / GDP) in dual-purpose farms.
---

# FincaControl - Producción Ganadera, Condiciones Fisiológicas, Lotes y Pesaje

Esta guía documenta la lógica de negocio oficial y normalizada de FincaControl para clasificación fisiológica del ganado bovino en Venezuela, transición automática de etapa por peso, gestión de lotes/potreros, catálogo personalizable de razas y control de leche y carne.

---

## 1. Identificación del Animal, Fecha de Nacimiento, Hierro, Lotes y Razas

### Distinción entre Número Identificador y Hierro (Contexto Venezolano)
* **Número Identificador (`ID_Numero`):** Código individual único en el rebaño activo de cada finca (ej. `042`, `104`, `201`). Se utiliza para búsquedas, pesajes, ordeños y genealogía (**Madre** y **Padre** mediante buscador filtrado por sexo, nunca listando todos los animales como chips). Al vender un animal en canal, su `ID_Numero` queda liberado para nuevas crías.
* **Nombre / Alias (`Nombre_Alias`):** **Opcional** (en rebaños de decenas o cientos de reses no todos los ejemplares poseen nombre propio).
* **Fecha de Nacimiento (`Fecha_Nacimiento`):** **Opcional** al dar de alta manualmente un animal y **llenada automáticamente** con la fecha del parto al registrar un nacimiento. Se muestra en la Hoja de Vida junto a la edad estimada cuando existe; su ausencia nunca bloquea el registro.
* **Hierro (`Hierro`):** Descripción de propiedad/procedencia (iniciales, letras o figura).
* **Lotes / Potreros (`LOTES` — Ubicar Lote y Cantidad por Lote):** Cada finca puede crear sus lotes (ej. *Lote Ordeño 1*, *Potrero Escotero*, *Lote Levante*, *Maternidad*), asignar o reubicar animales en un lote (**Ubicar lote**) y consultar el conteo total de cabezas por lote.

### Catálogo Extensible de Razas (`CatalogoRaza`)
* Razas precargadas (*Gyr Mestizo*, *Carora F1*, *Brahman*, *Guzerá*, *Pardo Suizo*, *Senepol*, *Romosinuano*) más razas personalizadas por finca.

---

## 2. Etapas y Clasificación Fisiológica Normalizada (10 Categorías)

Cada animal activo pertenece estrictamente a una de estas **10 categorías** según su sexo y desarrollo:

### Hembras (5 categorías)
1. **`Becerra`**: Desde el nacimiento hasta el destete (`< 180 kg`). Preñez: *No aplica*.
2. **`Mauta`**: Fase de levante post-destete (`180 kg` hasta `300 kg`). Preñez: *No aplica*.
3. **`Novilla`**: Hembra joven en desarrollo reproductivo (`> 300 kg` hasta su primer parto; **reemplaza** la antigua etiqueta *"Novilla de vientre"*). Puede estar **Preñada (`Sí`)** o **Vacía (`No`)**.
4. **`Vaca parida`**: Hembra adulta que ha parido y está en lactancia (**categoría operativa `Para Ordeño`**). Puede estar **Vacía (`No`)** — contabilizando sus *días vacía post-parto* — o nuevamente **Preñada (`Sí`)**.
5. **`Vaca escotera`**: Hembra adulta fuera de ordeño / seca (**unifica y elimina** la antigua etiqueta redundante *"Vaca seca"*). Puede estar **Preñada (`Sí`)** (en descanso pre-parto) o **Vacía (`No`)** (ganado escotero a revisar).

### Machos (5 categorías — `Preñez: No aplica`)
1. **`Becerro`**: Cría lactante (`< 180 kg`).
2. **`Maute`**: Levante post-destete (`180 kg` hasta `< 300 kg`).
3. **`Novillo / Torete`**: Crecimiento y ceba intermedia (`300 kg` hasta `< 450 kg`).
4. **`Toro`**: Macho adulto general / ceba pesada (`≥ 450 kg`).
5. **`Toro Reproductor`**: Padrote activo destinado a monta natural en la finca.

> **Regla de Censo por Categorías y "Para Ordeño":** En el padrón de ganado deben mostrarse filtros y **contadores exactos por cada una de las 10 categorías**, por **Lote**, y una categoría operativa dedicada **`Para Ordeño (N)`** que agrupa a las `Vaca parida` activas (indicando cuántas están aptas y cuántas en retiro sanitario).

---

## 3. Módulo de Ordeño Diario (Producción Lechera)

### Modalidades de Captura
1. **Entrada Individual:** Búsqueda rápida por `ID_Numero` sobre vacas disponibles **Para Ordeño** (`Vaca parida`).
2. **Entrada Masiva / Planilla de Vaquera:** Lista prefiltrada con las `Vaca parida` activas.

### Reglas de Validación de Campo
* **Rango Válido:** Advertir si los litros son `< 0.5 L` o `> 40.0 L` en una sola jornada.
* **Verificación de Sanidad Previa:** Si la vaca tiene retiro de leche vigente, desviar los litros a **Descarte** sin sumarlos al tanque comercial.

### Fórmulas Clave
* $\text{Total Día} = \text{Litros Mañana} + \text{Litros Tarde}$
* $\text{Promedio Litros/Vaca} = \frac{\sum \text{Litros Totales del Día}}{\text{N° Vacas Paridas en Ordeño}}$

---

## 4. Módulo de Pesaje, GDP y Transición Automática de Etapa

### Fórmula de Ganancia Diaria de Peso (GDP)
$$\text{GDP (kg/día)} = \frac{\text{Peso Actual (kg)} - \text{Peso Anterior (kg)}}{\text{Días Transcurridos Entre Pesajes}}$$

### Regla Obligatoria de Transición Automática por Peso al Guardar un Pesaje
Al registrar un nuevo pesaje en manga (tanto en el backend como en el modo offline local), si el animal se encuentra en etapa de crecimiento, el sistema **actualiza automáticamente su `condicion_fisiologica`** y notifica el cambio al usuario:

| Sexo | Etapa Actual | Umbral de Peso Registrado | Nueva Etapa Automática |
| :--- | :--- | :--- | :--- |
| **Hembra** | `Becerra` | `≥ 180 kg` y `≤ 300 kg` | `Mauta` |
| **Hembra** | `Becerra` o `Mauta` | **`> 300 kg`** | **`Novilla`** |
| **Macho** | `Becerro` | `≥ 180 kg` y `< 300 kg` | `Maute` |
| **Macho** | `Becerro` o `Maute` | `≥ 300 kg` y `< 450 kg` | `Novillo / Torete` |
| **Macho** | `Becerro`, `Maute` o `Novillo / Torete` | `≥ 450 kg` | `Toro` |

* **Restricción de seguridad:** El pesaje **nunca degrada** una etapa (ej. si una `Novilla` baja de 300 kg sigue siendo `Novilla`), ni altera etapas adultas reproductivas (`Vaca parida`, `Vaca escotera`, `Toro Reproductor`).

---

## 5. Hoja de Vida y Trazabilidad Interactiva
* La Hoja de Vida del animal debe mostrar `Fecha de Nacimiento` (y edad si existe), `Lote actual` (con acceso a **Ubicar lote**), `Días de preñez` o `Días vacía post-parto`, y convertir los contadores de eventos (**Ordeños**, **Pesajes**, **Sanidad**, **Reproducción**) en **botones interactivos** que desplieguen el historial cronológico específico de ese ejemplar.

---

## 6. Checklist de Implementación
- [ ] Normalizar las 10 categorías fisiológicas eliminando `Vaca seca` y `Novilla de vientre`, y agregando `Toro`.
- [ ] Aplicar la transición automática de condición fisiológica por peso (`Mauta > 300 kg → Novilla`, etc.) en backend y en caché local offline.
- [ ] Mantener `Nombre_Alias` y `Fecha_Nacimiento` opcionales en altas manuales, llenando `Fecha_Nacimiento` automáticamente en partos.
- [ ] Soportar gestión de `LOTES` (ubicar lote, cantidad por lote, filtro por lote) y vista `Para Ordeño (N)`.
- [ ] Usar buscadores filtrados por sexo para Madre (solo hembras) y Padre (solo machos / toros de inseminación) en lugar de listar todos los animales como botones.
- [ ] Hacer clickeables las tarjetas de trazabilidad en la Hoja de Vida para ver el detalle de cada tipo de evento del animal.
