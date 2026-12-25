---
name: fincacontrol-manejo-reproductivo
description: >-
  Use this skill when implementing reproductive workflows, normalized female physiological conditions
  (novilla, vaca parida, vaca escotera), pregnancy status with service date/sire on registration,
  artificial insemination bull catalog (Toros de Inseminación), pregnancy duration (> 240 days
  calving-soon alerts), open days after calving (vacas vacías, novillas vacías, ganado escotero),
  breeding logs (monta natural / inseminación), drying-off, calving events with automatic birth date
  and calf registration linked by animal identifier number.
---

# FincaControl - Manejo Reproductivo, Preñez, Toros de Inseminación y Ciclo de Cría

Esta guía define el ciclo reproductivo de la hembra bovina en FincaControl, el registro de preñez desde el alta del animal, el catálogo de **Toros de Inseminación (Pajuelas)**, las alertas de **vacas por parir (> 240 días)**, el monitoreo de **días vacía post-parto**, **vacas vacías**, **novillas vacías** y **ganado escotero por revisar**.

---

## 1. Condiciones Fisiológicas Reproductivas Normalizadas

* **`Toro` / `Toro Reproductor`:** Macho adulto (`Preñada: No aplica`). Los `Toro Reproductor` (y `Toro`) aparecen en el buscador de padrotes para monta natural.
* **`Novilla`:** Hembra joven (`> 300 kg`, promovida automáticamente desde `Mauta` al superar 300 kg) hasta su primer parto. Puede estar **Preñada (`Sí`)** o **Vacía (`No` — listado de *Novillas vacías*)**.
* **`Vaca parida`:** Hembra adulta en lactancia (disponible **Para Ordeño**). Puede estar **Vacía (`No` — listado de *Vacas vacías*, midiendo *días vacía después del parto*)** o **Preñada (`Sí`)**.
* **`Vaca escotera`:** Hembra adulta fuera de ordeño / seca (**unifica y elimina** *"Vaca seca"*). Puede estar:
  * **Preñada (`Sí`)**: en descanso pre-parto (ej. tras secado o con `> 240 días` próxima a parir).
  * **Vacía (`No`)**: **Ganado escotero por revisar** (no produce leche y no está preñada; requiere atención zootécnica o descarte).

```mermaid
stateDiagram-v2
    [*] --> Mauta: Destete (>= 180 kg)
    Mauta --> Novilla: Pesaje > 300 kg (Automático)
    Novilla --> Novilla_Prenada: Monta Natural / IA (Fecha de salto + Padrote/Pajuela)
    Novilla_Prenada --> Vaca_Parida: Primer Parto (Registra fecha_nacimiento cría, Preñada = No)
    Vaca_Parida --> Vaca_Parida_Prenada: Servicio + Diagnóstico Positivo (Preñada = Sí)
    Vaca_Parida_Prenada --> Vaca_Escotera: Secado (~60d antes del parto, Preñada = Sí)
    Vaca_Parida --> Vaca_Escotera: Cese de lactancia sin preñez (Escotera vacía -> Revisar)
    Vaca_Escotera --> Vaca_Parida: Nuevo Parto (Preñada = No, reinicia días vacía post-parto)
```

---

## 2. Catálogo de Toros de Inseminación (`TOROS_INSEMINACION`)

Cada finca dispone de un registro dedicado para toros externos / semen de inseminación artificial:
* Campos: `id_toro_ia`, `id_finca`, `codigo_pajuela` (único por finca), `nombre_toro`, `raza`, `procedencia_proveedor`, `dosis_disponibles` (opcional), `activo`.
* Al registrar una **Inseminación Artificial** (tanto en Módulo Reproducción como al dar de alta una hembra ya preñada), el usuario selecciona un toro registrado en este catálogo (o puede registrar uno nuevo en el acto).

---

## 3. Registro de Preñez Inicial al Dar de Alta un Animal

Cuando en el formulario de **Registro de Animal** se activa `¿Está Preñada? = Sí` (disponible solo para `Novilla`, `Vaca parida` y `Vaca escotera`), el sistema solicita ahí mismo:
1. **Tipo de Servicio:** `Monta Natural` o `Inseminación Artificial`.
2. **Fecha de Salto / Inseminación (`fecha_ultimo_servicio`):** Fecha ISO (`YYYY-MM-DD`) para calcular **Tiempo de preñez (días)** y fecha proyectada de parto.
3. **Padrote Utilizado:**
   * Si es `Monta Natural`: buscador filtrado **solo por machos** de la finca (`Toro Reproductor` / `Toro`).
   * Si es `Inseminación Artificial`: selector del **Catálogo de Toros de Inseminación**.
4. Al guardar el animal, se almacena el estado de gestación y se crea automáticamente el registro inicial en `EVENTOS_REPRODUCTIVOS` para conservar trazabilidad completa.

---

## 4. Parámetros Temporales, Fórmulas y Listados de Control

| Indicador / Alerta | Parámetro / Regla | Fórmula |
| :--- | :--- | :--- |
| **Tiempo de Preñez** | Días transcurridos desde el salto/IA | $\text{Días Preñez} = \text{Hoy} - \text{Fecha de Salto/IA}$ |
| **Fecha Estimada de Parto** | 283 días promedio | $\text{Fecha Parto} = \text{Fecha de Salto/IA} + 283 \text{ días}$ |
| **Vacas por Parir (Alerta Crítica)** | **Más de 240 días de preñada** | $\text{Esta\_Prenada} = \text{Sí} \land \text{Días Preñez} > 240$ |
| **Alerta de Secado** | 60 días antes del parto (~223 días de preñez) | $\text{Fecha Secado} = \text{Fecha Parto} - 60 \text{ días}$ |
| **Tiempo de Vaca Vacía Post-Parto** | Días abiertos desde el último parto | $\text{Días Vacía} = \text{Hoy} - \text{Fecha Último Parto}$ *(si `Preñada = No`)* |

### Listados Operativos Obligatorios en Reproducción
1. **Vacas por Parir (`> 240 días` de preñez):** Ordenadas de mayor a menor tiempo de gestación con días restantes al parto.
2. **Vacas Vacías (`Vaca parida` y `Vaca escotera` con `Preñada = No`):** Mostrando el **tiempo de vaca vacía después del parto** (días abiertos).
3. **Novillas Vacías (`Novilla` con `Preñada = No`):** Listas para programación de monta o inseminación.
4. **Ganado Escotero por Revisar (`Vaca escotera`):** Diferenciando escoteras preñadas en descanso vs. escoteras vacías que requieren revisión veterinaria/reproductiva.

---

## 5. Flujo Integrado de Registro de Parto
1. **Actualización de la Madre:** Pasa a `Vaca parida`, `Esta_Prenada = No`, limpia `fecha_ultimo_servicio` y registra `fecha_ultimo_parto = fecha_evento` (iniciando el contador de días vacía post-parto).
2. **Alta Automática de la Cría:**
   * `ID_Numero` (único activo), `Hierro`, `Nombre_Alias` (**opcional**), `Sexo`, `Raza`, `Peso_Kg`, `id_lote` (hereda o elige lote) y **`fecha_nacimiento = fecha_evento` (automática)**.
   * Condición inicial: `Becerro` o `Becerra`.
   * Genealogía: `Madre` = vaca parida; `Padre` = toro de monta natural o referencia del toro de inseminación del servicio origen.
3. **Validación Preventiva de Endogamia:** Advierte si el padrote seleccionado comparte progenitor directo con la hembra.

---

## 6. Checklist de Implementación
- [ ] Eliminar `Vaca seca` y `Novilla de vientre`; usar `Vaca escotera` y `Novilla`.
- [ ] Al registrar `Secado`, cambiar la condición de la vaca a `Vaca escotera` (manteniendo `Esta_Prenada = Sí`).
- [ ] Soportar registro completo de preñez (tipo servicio, fecha salto/IA, padrote o toro IA) directamente al dar de alta un animal preñado.
- [ ] Implementar catálogo `TOROS_INSEMINACION` aislado por `id_finca`.
- [ ] Exponer listados y alertas de: **Vacas por parir (> 240 días)**, **Vacas vacías (días post-parto)**, **Novillas vacías** y **Ganado escotero por revisar**.
- [ ] Guardar `fecha_nacimiento` automáticamente en la cría al registrar un parto.
