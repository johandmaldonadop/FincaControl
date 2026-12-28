import re
import uuid
from datetime import date, timedelta
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status

from ..database import (
    fetch_all,
    fetch_one,
    is_unique_violation,
    now_ms,
    registrar_auditoria,
    transaction,
)
from ..schemas import (
    AsignarLoteAnimalRequest,
    ConfiguracionUpdateRequest,
    CrearAnimalRequest,
    CrearLoteRequest,
    CrearRazaRequest,
    CrearToroInseminacionRequest,
    RegistrarFallecimientoRequest,
)
from ..security import get_current_user, require_admin

router = APIRouter(prefix="/api/v1", tags=["Configuración, Razas, Lotes, Toros IA y Censo (Multi-Finca)"])


def _slugify(text: str) -> str:
    slug = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")
    return slug or f"raza-{uuid.uuid4().hex[:8]}"


def _tanque_id_for_finca(id_finca: str) -> str:
    return "tanque-01" if id_finca == "finca-01" else f"tanque-{id_finca}"


def normalizar_condicion_fisiologica(cond: str) -> str:
    limpio = (cond or "").strip()
    if limpio == "Vaca seca":
        return "Vaca escotera"
    if limpio == "Novilla de vientre":
        return "Novilla"
    return limpio


def _dias_desde_iso(fecha_iso: Optional[str], hoy: date) -> Optional[int]:
    if not fecha_iso:
        return None
    try:
        d = date.fromisoformat(str(fecha_iso)[:10])
        diff = (hoy - d).days
        return diff if diff >= 0 else 0
    except ValueError:
        return None


@router.get("/configuracion")
def obtener_configuracion(user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    id_tanque = _tanque_id_for_finca(id_finca)
    cfg = fetch_one("SELECT * FROM CONFIGURACION_FINCA WHERE id_finca = ?", (id_finca,))
    tanque = fetch_one("SELECT * FROM TANQUE_LECHE WHERE id_tanque = ?", (id_tanque,))
    return {"configuracion": cfg, "tanque": tanque}


@router.put("/configuracion")
def actualizar_configuracion(body: ConfiguracionUpdateRequest, admin=Depends(require_admin)):
    id_finca = admin.get("id_finca") or "finca-01"
    id_tanque = _tanque_id_for_finca(id_finca)
    ts = now_ms()
    with transaction() as conn:
        conn.execute(
            """
            UPDATE CONFIGURACION_FINCA
            SET nombre_finca = ?, hierro_oficial = ?, proposito_principal = ?,
                ubicacion = ?, capacidad_tanque_litros = ?, precio_ref_leche = ?,
                precio_ref_carne_kg = ?, dias_gestacion_ref = ?,
                dias_alerta_secado = ?, actualizado_en = ?
            WHERE id_finca = ?
            """,
            (
                body.nombre_finca.strip(),
                body.hierro_oficial.strip(),
                body.proposito_principal,
                body.ubicacion.strip() if body.ubicacion else None,
                body.capacidad_tanque_litros,
                body.precio_ref_leche,
                body.precio_ref_carne_kg,
                body.dias_gestacion_ref,
                body.dias_alerta_secado,
                ts,
                id_finca,
            ),
        )
        conn.execute(
            "UPDATE TANQUE_LECHE SET capacidad_maxima_litros = ?, ultima_actualizacion = ? WHERE id_tanque = ?",
            (body.capacidad_tanque_litros, ts, id_tanque),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Configuración",
            tipo_accion="Actualización de Parámetros de Finca",
            entidad_afectada="CONFIGURACION_FINCA",
            id_entidad_afectada=id_finca,
            datos=body.model_dump(),
            id_finca=id_finca,
        )
    return {"mensaje": "Configuración actualizada y auditada en SQLite Cloud."}


@router.get("/razas")
def listar_razas(user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    razas = fetch_all(
        "SELECT * FROM CATALOGO_RAZAS WHERE id_finca IS NULL OR id_finca = ? ORDER BY es_personalizada ASC, nombre_raza ASC",
        (id_finca,),
    )
    for r in razas:
        r["es_personalizada"] = bool(r["es_personalizada"])
    return {"total": len(razas), "razas": razas}


@router.post("/razas", status_code=status.HTTP_201_CREATED)
def crear_raza(body: CrearRazaRequest, admin=Depends(require_admin)):
    id_finca = admin.get("id_finca") or "finca-01"
    nombre = body.nombre_raza.strip()
    if not nombre:
        raise HTTPException(status_code=400, detail="El nombre de la raza no puede estar vacío.")

    with transaction() as conn:
        existente = conn.fetch_one(
            "SELECT * FROM CATALOGO_RAZAS WHERE (id_finca IS NULL OR id_finca = ?) AND LOWER(nombre_raza) = ?",
            (id_finca, nombre.lower()),
        )
        if existente:
            existente["es_personalizada"] = bool(existente["es_personalizada"])
            return {"mensaje": "La raza ya existía en el catálogo.", "raza": existente}

        id_raza = _slugify(nombre)
        if conn.fetch_one("SELECT id_raza FROM CATALOGO_RAZAS WHERE id_raza = ?", (id_raza,)):
            id_raza = f"{id_raza}-{uuid.uuid4().hex[:6]}"

        ts = now_ms()
        conn.execute(
            "INSERT INTO CATALOGO_RAZAS (id_raza, id_finca, nombre_raza, es_personalizada, creado_en) VALUES (?, ?, ?, 1, ?)",
            (id_raza, id_finca, nombre, ts),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Configuración",
            tipo_accion="Alta de Raza Personalizada",
            entidad_afectada="CATALOGO_RAZAS",
            id_entidad_afectada=id_raza,
            datos={"id_raza": id_raza, "nombre_raza": nombre},
            id_finca=id_finca,
        )

    return {
        "mensaje": "Nueva raza registrada permanentemente.",
        "raza": {"id_raza": id_raza, "nombre_raza": nombre, "es_personalizada": True},
    }


# --- Gestión de Lotes / Potreros (Ubicar Lote y Cantidad por Lote) ---


@router.get("/lotes")
def listar_lotes(user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    rows = fetch_all(
        """
        SELECT l.*,
               COUNT(CASE WHEN a.estado_actual = 'Activo' THEN 1 END) AS cantidad_animales
        FROM LOTES l
        LEFT JOIN ANIMALES a ON a.id_lote = l.id_lote AND a.id_finca = l.id_finca
        WHERE l.id_finca = ? AND l.activo = 1
        GROUP BY l.id_lote
        ORDER BY l.nombre_lote ASC
        """,
        (id_finca,),
    )
    for r in rows:
        r["activo"] = bool(r["activo"])
        r["cantidad_animales"] = int(r["cantidad_animales"] or 0)
    return {"total": len(rows), "lotes": rows}


@router.post("/lotes", status_code=status.HTTP_201_CREATED)
def crear_lote(body: CrearLoteRequest, admin=Depends(require_admin)):
    id_finca = admin.get("id_finca") or "finca-01"
    nombre = body.nombre_lote.strip()
    if not nombre:
        raise HTTPException(status_code=400, detail="El nombre del lote no puede estar vacío.")

    ts = now_ms()
    with transaction() as conn:
        existente = conn.fetch_one(
            "SELECT * FROM LOTES WHERE id_finca = ? AND LOWER(nombre_lote) = ? AND activo = 1",
            (id_finca, nombre.lower()),
        )
        if existente:
            existente["activo"] = bool(existente["activo"])
            return {"mensaje": "El lote ya existía en tu finca.", "lote": existente}

        candidato = (body.id_lote or "").strip()
        id_lote = candidato or f"lot-{uuid.uuid4().hex[:12]}"
        if candidato and conn.fetch_one("SELECT id_lote FROM LOTES WHERE id_lote = ?", (candidato,)):
            id_lote = f"lot-{uuid.uuid4().hex[:12]}"

        conn.execute(
            """
            INSERT INTO LOTES (id_lote, id_finca, nombre_lote, tipo_lote, descripcion, activo, creado_en)
            VALUES (?, ?, ?, ?, ?, 1, ?)
            """,
            (
                id_lote,
                id_finca,
                nombre,
                (body.tipo_lote or "General").strip(),
                body.descripcion.strip() if body.descripcion else None,
                ts,
            ),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Censo",
            tipo_accion="Creación de Lote",
            entidad_afectada="LOTES",
            id_entidad_afectada=id_lote,
            datos={"id_lote": id_lote, "nombre_lote": nombre, "tipo_lote": body.tipo_lote},
            id_finca=id_finca,
        )

    return {
        "mensaje": f"Lote '{nombre}' creado correctamente.",
        "lote": {
            "id_lote": id_lote,
            "id_finca": id_finca,
            "nombre_lote": nombre,
            "tipo_lote": (body.tipo_lote or "General").strip(),
            "descripcion": body.descripcion.strip() if body.descripcion else None,
            "activo": True,
            "cantidad_animales": 0,
        },
    }


@router.patch("/animales/{id_animal}/lote")
def asignar_lote_animal(id_animal: str, body: AsignarLoteAnimalRequest, user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    ts = now_ms()
    with transaction() as conn:
        animal = conn.fetch_one(
            """
            SELECT id_animal, numero_identificador, id_lote
            FROM ANIMALES
            WHERE id_finca = ? AND (id_animal = ? OR (numero_identificador = ? AND estado_actual = 'Activo'))
            """,
            (id_finca, id_animal, id_animal),
        )
        if not animal:
            raise HTTPException(status_code=404, detail="Animal no encontrado en tu finca.")

        id_lote_final = (body.id_lote or "").strip() or None
        nombre_lote = None
        if id_lote_final:
            lote = conn.fetch_one(
                "SELECT id_lote, nombre_lote FROM LOTES WHERE id_lote = ? AND id_finca = ? AND activo = 1",
                (id_lote_final, id_finca),
            )
            if not lote:
                raise HTTPException(status_code=404, detail="El lote seleccionado no existe en tu finca.")
            nombre_lote = lote["nombre_lote"]

        conn.execute(
            "UPDATE ANIMALES SET id_lote = ?, actualizado_en = ? WHERE id_animal = ? AND id_finca = ?",
            (id_lote_final, ts, animal["id_animal"], id_finca),
        )
        registrar_auditoria(
            conn,
            id_usuario=user["id_usuario"],
            rol_momento=user["rol"],
            modulo="Censo",
            tipo_accion="Ubicación en Lote",
            entidad_afectada="ANIMALES",
            id_entidad_afectada=animal["id_animal"],
            datos={
                "numero_identificador": animal["numero_identificador"],
                "id_lote": id_lote_final,
                "nombre_lote": nombre_lote,
            },
            id_finca=id_finca,
        )

    return {
        "mensaje": f"Animal #{animal['numero_identificador']} ubicado en {nombre_lote or 'Sin lote asignado'}.",
        "id_animal": animal["id_animal"],
        "id_lote": id_lote_final,
        "nombre_lote": nombre_lote,
    }


# --- Catálogo de Toros de Inseminación (Pajuelas) ---


@router.get("/toros-inseminacion")
def listar_toros_inseminacion(user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    rows = fetch_all(
        "SELECT * FROM TOROS_INSEMINACION WHERE id_finca = ? AND activo = 1 ORDER BY nombre_toro ASC",
        (id_finca,),
    )
    for r in rows:
        r["activo"] = bool(r["activo"])
    return {"total": len(rows), "toros_inseminacion": rows}


@router.post("/toros-inseminacion", status_code=status.HTTP_201_CREATED)
def crear_toro_inseminacion(body: CrearToroInseminacionRequest, user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    codigo = body.codigo_pajuela.strip()
    nombre = body.nombre_toro.strip()
    raza = body.raza.strip()
    if not codigo or not nombre or not raza:
        raise HTTPException(status_code=400, detail="Código de pajuela, nombre del toro y raza son obligatorios.")

    ts = now_ms()
    try:
        with transaction() as conn:
            dup = conn.fetch_one(
                "SELECT id_toro_ia FROM TOROS_INSEMINACION WHERE id_finca = ? AND LOWER(codigo_pajuela) = LOWER(?)",
                (id_finca, codigo),
            )
            if dup:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"El código de pajuela '{codigo}' ya está registrado en el catálogo de tu finca.",
                )

            candidato = (body.id_toro_ia or "").strip()
            id_toro_ia = candidato or f"tia-{uuid.uuid4().hex[:12]}"
            if candidato and conn.fetch_one(
                "SELECT id_toro_ia FROM TOROS_INSEMINACION WHERE id_toro_ia = ?", (candidato,)
            ):
                id_toro_ia = f"tia-{uuid.uuid4().hex[:12]}"

            conn.execute(
                """
                INSERT INTO TOROS_INSEMINACION (
                    id_toro_ia, id_finca, codigo_pajuela, nombre_toro, raza,
                    procedencia, dosis_disponibles, activo, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)
                """,
                (
                    id_toro_ia,
                    id_finca,
                    codigo,
                    nombre,
                    raza,
                    body.procedencia.strip() if body.procedencia else None,
                    body.dosis_disponibles,
                    ts,
                ),
            )
            registrar_auditoria(
                conn,
                id_usuario=user["id_usuario"],
                rol_momento=user["rol"],
                modulo="Reproducción",
                tipo_accion="Registro de Toro de Inseminación",
                entidad_afectada="TOROS_INSEMINACION",
                id_entidad_afectada=id_toro_ia,
                datos={"codigo_pajuela": codigo, "nombre_toro": nombre, "raza": raza},
                id_finca=id_finca,
            )
    except HTTPException:
        raise
    except Exception as exc:
        if is_unique_violation(exc):
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"El código de pajuela '{codigo}' ya está registrado.",
            )
        raise

    return {
        "mensaje": f"Toro de inseminación '{nombre}' ({codigo}) registrado.",
        "toro_inseminacion": {
            "id_toro_ia": id_toro_ia,
            "id_finca": id_finca,
            "codigo_pajuela": codigo,
            "nombre_toro": nombre,
            "raza": raza,
            "procedencia": body.procedencia.strip() if body.procedencia else None,
            "dosis_disponibles": body.dosis_disponibles,
            "activo": True,
        },
    }


def _enriquecer_retiros_animales(animales_rows: list, id_finca: str) -> list:
    if not animales_rows:
        return []
    hoy = date.today()
    hoy_iso = hoy.isoformat()
    retiros = fetch_all(
        """
        SELECT aes.id_animal,
               MAX(es.fecha_fin_retiro_leche) AS max_retiro_leche,
               MAX(es.fecha_fin_retiro_carne) AS max_retiro_carne
        FROM ANIMAL_EVENTOS_SANITARIOS aes
        JOIN EVENTOS_SANITARIOS es ON es.id_evento_sanitario = aes.id_evento_sanitario
        WHERE aes.retiro_vigente = 1 AND es.id_finca = ?
        GROUP BY aes.id_animal
        """,
        (id_finca,),
    )
    mapa_retiros = {r["id_animal"]: r for r in retiros}

    for a in animales_rows:
        info = mapa_retiros.get(a["id_animal"])
        fin_leche = info["max_retiro_leche"] if info else None
        fin_carne = info["max_retiro_carne"] if info else None
        cond = normalizar_condicion_fisiologica(a.get("condicion_fisiologica") or "")
        prenada = bool(a.get("esta_prenada"))

        dias_prenez = _dias_desde_iso(a.get("fecha_ultimo_servicio"), hoy) if prenada else None
        dias_vacia = _dias_desde_iso(a.get("fecha_ultimo_parto"), hoy) if (not prenada and a.get("sexo") == "Hembra") else None

        a["condicion_fisiologica"] = cond
        a["esta_prenada"] = prenada
        a["retiro_leche_hasta"] = fin_leche
        a["retiro_carne_hasta"] = fin_carne
        a["en_retiro_leche"] = bool(fin_leche and fin_leche >= hoy_iso)
        a["en_retiro_carne"] = bool(fin_carne and fin_carne >= hoy_iso)
        a["dias_prenez"] = dias_prenez
        a["por_parir_240"] = bool(dias_prenez is not None and dias_prenez > 240)
        a["dias_vacia_post_parto"] = dias_vacia
        a["disponible_para_ordeno"] = bool(cond == "Vaca parida" and a.get("estado_actual") == "Activo")
    return animales_rows


@router.get("/animales")
def listar_animales(
    estado: Optional[str] = "Activo",
    condicion: Optional[str] = None,
    id_lote: Optional[str] = None,
    user=Depends(get_current_user),
):
    id_finca = user.get("id_finca") or "finca-01"
    sql = """
        SELECT a.*, r.nombre_raza,
               l.nombre_lote,
               m.numero_identificador AS numero_madre,
               p.numero_identificador AS numero_padre,
               ps.numero_identificador AS numero_padrote_actual,
               ps.nombre_alias AS nombre_padrote_actual,
               tia.codigo_pajuela AS codigo_toro_ia_actual,
               tia.nombre_toro AS nombre_toro_ia_actual
        FROM ANIMALES a
        LEFT JOIN CATALOGO_RAZAS r ON r.id_raza = a.id_raza
        LEFT JOIN LOTES l ON l.id_lote = a.id_lote
        LEFT JOIN ANIMALES m ON m.id_animal = a.id_madre
        LEFT JOIN ANIMALES p ON p.id_animal = a.id_padre
        LEFT JOIN ANIMALES ps ON ps.id_animal = a.id_padrote_actual
        LEFT JOIN TOROS_INSEMINACION tia ON tia.id_toro_ia = a.id_toro_inseminacion_actual
        WHERE a.id_finca = ?
    """
    params = [id_finca]
    if estado and estado.upper() != "TODOS":
        sql += " AND a.estado_actual = ?"
        params.append(estado)
    if condicion:
        sql += " AND a.condicion_fisiologica = ?"
        params.append(normalizar_condicion_fisiologica(condicion))
    if id_lote:
        sql += " AND a.id_lote = ?"
        params.append(id_lote)
    sql += " ORDER BY a.numero_identificador ASC"

    rows = fetch_all(sql, tuple(params))
    return {"total": len(rows), "animales": _enriquecer_retiros_animales(rows, id_finca)}


@router.get("/animales/{id_animal}")
def obtener_hoja_vida_animal(id_animal: str, user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    animal = fetch_one(
        """
        SELECT a.*, r.nombre_raza,
               l.nombre_lote,
               m.numero_identificador AS numero_madre, m.nombre_alias AS nombre_madre,
               p.numero_identificador AS numero_padre, p.nombre_alias AS nombre_padre,
               ps.numero_identificador AS numero_padrote_actual, ps.nombre_alias AS nombre_padrote_actual,
               tia.codigo_pajuela AS codigo_toro_ia_actual, tia.nombre_toro AS nombre_toro_ia_actual
        FROM ANIMALES a
        LEFT JOIN CATALOGO_RAZAS r ON r.id_raza = a.id_raza
        LEFT JOIN LOTES l ON l.id_lote = a.id_lote
        LEFT JOIN ANIMALES m ON m.id_animal = a.id_madre
        LEFT JOIN ANIMALES p ON p.id_animal = a.id_padre
        LEFT JOIN ANIMALES ps ON ps.id_animal = a.id_padrote_actual
        LEFT JOIN TOROS_INSEMINACION tia ON tia.id_toro_ia = a.id_toro_inseminacion_actual
        WHERE a.id_finca = ?
          AND (a.id_animal = ? OR (a.numero_identificador = ? AND a.estado_actual = 'Activo'))
        """,
        (id_finca, id_animal, id_animal),
    )
    if not animal:
        raise HTTPException(status_code=404, detail="Animal no encontrado en tu finca.")

    animal = _enriquecer_retiros_animales([animal], id_finca)[0]
    aid = animal["id_animal"]

    ordenos = fetch_all(
        "SELECT * FROM REGISTROS_ORDENO WHERE id_animal = ? AND id_finca = ? ORDER BY fecha_hora DESC LIMIT 30",
        (aid, id_finca),
    )
    pesajes = fetch_all(
        "SELECT * FROM REGISTROS_PESAJE WHERE id_animal = ? AND id_finca = ? ORDER BY fecha_pesaje DESC LIMIT 30",
        (aid, id_finca),
    )
    sanidad = fetch_all(
        """
        SELECT es.*
        FROM ANIMAL_EVENTOS_SANITARIOS aes
        JOIN EVENTOS_SANITARIOS es ON es.id_evento_sanitario = aes.id_evento_sanitario
        WHERE aes.id_animal = ? AND es.id_finca = ?
        ORDER BY es.fecha_aplicacion DESC LIMIT 30
        """,
        (aid, id_finca),
    )
    reproduccion = fetch_all(
        """
        SELECT er.*,
               m.numero_identificador AS numero_macho, m.nombre_alias AS nombre_macho,
               tia.codigo_pajuela AS codigo_toro_ia, tia.nombre_toro AS nombre_toro_ia
        FROM EVENTOS_REPRODUCTIVOS er
        LEFT JOIN ANIMALES m ON m.id_animal = er.id_macho
        LEFT JOIN TOROS_INSEMINACION tia ON tia.id_toro_ia = er.id_toro_inseminacion
        WHERE er.id_hembra = ? AND er.id_finca = ?
        ORDER BY er.fecha_evento DESC LIMIT 30
        """,
        (aid, id_finca),
    )
    return {
        "animal": animal,
        "historial_ordenos": ordenos,
        "historial_pesajes": pesajes,
        "historial_sanitario": sanidad,
        "historial_reproductivo": reproduccion,
    }


@router.post("/animales", status_code=status.HTTP_201_CREATED)
def crear_animal_manual(body: CrearAnimalRequest, admin=Depends(require_admin)):
    id_finca = admin.get("id_finca") or "finca-01"
    numero = body.numero_identificador.strip().lstrip("#")
    condicion = normalizar_condicion_fisiologica(body.condicion_fisiologica)

    etapas_no_prenables = {
        "Becerro",
        "Becerra",
        "Maute",
        "Mauta",
        "Novillo",
        "Novillo / Torete",
        "Toro",
        "Toro Reproductor",
    }
    if body.sexo == "Macho" or condicion in etapas_no_prenables:
        prenada_int = 0
    else:
        # Novilla, Vaca parida y Vaca escotera admiten Preñada = Sí o No (permite escoteras vacías por revisar)
        prenada_int = 1 if body.esta_prenada else 0

    candidato_aid = (body.id_animal or "").strip()
    id_animal = candidato_aid or f"ani-{uuid.uuid4()}"
    ts = now_ms()

    try:
        with transaction() as conn:
            duplicado = conn.fetch_one(
                "SELECT id_animal, nombre_alias FROM ANIMALES WHERE id_finca = ? AND numero_identificador = ? AND estado_actual = 'Activo'",
                (id_finca, numero),
            )
            if duplicado:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"El N° Identificador #{numero} ya está en uso por '{duplicado['nombre_alias']}' en el censo activo de tu finca.",
                )

            if candidato_aid and conn.fetch_one(
                "SELECT id_animal FROM ANIMALES WHERE id_animal = ?", (candidato_aid,)
            ):
                id_animal = f"ani-{uuid.uuid4()}"

            raza = conn.fetch_one(
                "SELECT id_raza FROM CATALOGO_RAZAS WHERE (id_finca IS NULL OR id_finca = ?) AND (id_raza = ? OR LOWER(nombre_raza) = LOWER(?))",
                (id_finca, body.id_raza, body.id_raza),
            )
            if not raza:
                raise HTTPException(
                    status_code=400,
                    detail=f"La raza '{body.id_raza}' no existe en el catálogo de tu finca.",
                )

            cfg = conn.fetch_one("SELECT * FROM CONFIGURACION_FINCA WHERE id_finca = ?", (id_finca,))
            hierro = (body.hierro or "").strip() or (cfg["hierro_oficial"] if cfg else "Hierro Oficial")

            id_lote = None
            if body.id_lote and body.id_lote.strip():
                lote = conn.fetch_one(
                    "SELECT id_lote FROM LOTES WHERE id_lote = ? AND id_finca = ? AND activo = 1",
                    (body.id_lote.strip(), id_finca),
                )
                if lote:
                    id_lote = lote["id_lote"]

            id_madre = None
            if body.numero_madre:
                m = conn.fetch_one(
                    "SELECT id_animal FROM ANIMALES WHERE id_finca = ? AND sexo = 'Hembra' AND (numero_identificador = ? OR id_animal = ?)",
                    (id_finca, body.numero_madre.strip().lstrip("#"), body.numero_madre.strip()),
                )
                if m:
                    id_madre = m["id_animal"]

            id_padre = None
            if body.numero_padre:
                p = conn.fetch_one(
                    "SELECT id_animal FROM ANIMALES WHERE id_finca = ? AND sexo = 'Macho' AND (numero_identificador = ? OR id_animal = ?)",
                    (id_finca, body.numero_padre.strip().lstrip("#"), body.numero_padre.strip()),
                )
                if p:
                    id_padre = p["id_animal"]

            # Datos de preñez inicial (si esta_prenada == True)
            fecha_srv = (body.fecha_ultimo_servicio[:10] if (prenada_int and body.fecha_ultimo_servicio) else None)
            tipo_srv = (body.tipo_servicio_actual.strip() if (prenada_int and body.tipo_servicio_actual) else None)
            id_padrote_srv = None
            id_toro_ia_srv = None
            if prenada_int:
                if body.numero_padrote_servicio:
                    ps = conn.fetch_one(
                        "SELECT id_animal FROM ANIMALES WHERE id_finca = ? AND sexo = 'Macho' AND (numero_identificador = ? OR id_animal = ?)",
                        (id_finca, body.numero_padrote_servicio.strip().lstrip("#"), body.numero_padrote_servicio.strip()),
                    )
                    if ps:
                        id_padrote_srv = ps["id_animal"]
                if body.id_toro_inseminacion_actual:
                    tia = conn.fetch_one(
                        "SELECT id_toro_ia FROM TOROS_INSEMINACION WHERE id_finca = ? AND (id_toro_ia = ? OR LOWER(codigo_pajuela) = LOWER(?))",
                        (id_finca, body.id_toro_inseminacion_actual.strip(), body.id_toro_inseminacion_actual.strip()),
                    )
                    if tia:
                        id_toro_ia_srv = tia["id_toro_ia"]

            fecha_nac = body.fecha_nacimiento[:10] if body.fecha_nacimiento else None
            fecha_ult_parto = body.fecha_ultimo_parto[:10] if body.fecha_ultimo_parto else None

            conn.execute(
                """
                INSERT INTO ANIMALES (
                    id_animal, id_finca, numero_identificador, hierro, nombre_alias, sexo,
                    fecha_nacimiento, id_raza, id_lote, proposito, condicion_fisiologica, esta_prenada,
                    fecha_ultimo_servicio, tipo_servicio_actual, id_padrote_actual,
                    id_toro_inseminacion_actual, fecha_ultimo_parto,
                    id_madre, id_padre, peso_actual_kg, estado_actual, creado_en, actualizado_en
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'Activo', ?, ?)
                """,
                (
                    id_animal,
                    id_finca,
                    numero,
                    hierro,
                    body.nombre_alias.strip(),
                    body.sexo,
                    fecha_nac,
                    raza["id_raza"],
                    id_lote,
                    body.proposito,
                    condicion,
                    prenada_int,
                    fecha_srv,
                    tipo_srv,
                    id_padrote_srv,
                    id_toro_ia_srv,
                    fecha_ult_parto,
                    id_madre,
                    id_padre,
                    body.peso_actual_kg,
                    ts,
                    ts,
                ),
            )

            # Si se registró ya preñada con fecha de salto/IA, crear automáticamente el evento reproductivo inicial
            if prenada_int and fecha_srv:
                dias_gest = int(cfg["dias_gestacion_ref"]) if cfg else 283
                dias_sec = int(cfg["dias_alerta_secado"]) if cfg else 60
                f_ev_d = date.fromisoformat(fecha_srv)
                f_parto = (f_ev_d + timedelta(days=dias_gest)).isoformat()
                f_secado = (f_ev_d + timedelta(days=dias_gest - dias_sec)).isoformat()
                conn.execute(
                    """
                    INSERT INTO EVENTOS_REPRODUCTIVOS (
                        id_evento_reproductivo, id_finca, clave_envio_origen, id_hembra, tipo_evento,
                        tipo_servicio, id_macho, id_toro_inseminacion, fecha_evento, resultado,
                        fecha_estimada_parto, fecha_alerta_secado, id_cria_generada, observaciones,
                        id_usuario, creado_en
                    ) VALUES (?, ?, ?, ?, 'Inseminación / Monta', ?, ?, ?, ?, 'Preñada registrada al alta', ?, ?, NULL, ?, ?, ?)
                    """,
                    (
                        f"rep-{uuid.uuid4()}",
                        id_finca,
                        f"alta-prenez-{id_animal}",
                        id_animal,
                        tipo_srv or "Monta Natural",
                        id_padrote_srv,
                        id_toro_ia_srv,
                        fecha_srv,
                        f_parto,
                        f_secado,
                        "Gestación registrada durante el alta en el censo.",
                        admin["id_usuario"],
                        ts,
                    ),
                )

            registrar_auditoria(
                conn,
                id_usuario=admin["id_usuario"],
                rol_momento=admin["rol"],
                modulo="Censo",
                tipo_accion="Alta Manual de Animal",
                entidad_afectada="ANIMALES",
                id_entidad_afectada=id_animal,
                datos={
                    "numero_identificador": numero,
                    "nombre_alias": body.nombre_alias.strip(),
                    "condicion_fisiologica": condicion,
                    "peso_actual_kg": body.peso_actual_kg,
                    "fecha_nacimiento": fecha_nac,
                    "id_lote": id_lote,
                    "esta_prenada": bool(prenada_int),
                    "fecha_ultimo_servicio": fecha_srv,
                },
                id_finca=id_finca,
            )
    except HTTPException:
        raise
    except Exception as exc:
        if is_unique_violation(exc):
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"El N° Identificador #{numero} ya está en uso en el censo activo de tu finca.",
            )
        raise

    return {
        "mensaje": f"Animal #{numero} incorporado al censo activo.",
        "id_animal": id_animal,
        "numero_identificador": numero,
        "condicion_fisiologica": condicion,
    }


@router.post("/animales/{id_animal}/fallecimiento")
def registrar_fallecimiento_animal(
    id_animal: str,
    body: RegistrarFallecimientoRequest,
    admin=Depends(require_admin),
):
    """Registra la muerte/defunción de un animal activo, libera su N° ID y conserva su trazabilidad."""
    id_finca = admin.get("id_finca") or "finca-01"
    ts = now_ms()
    fecha_baja = body.fecha_fallecimiento[:10]
    causa = body.causa.strip() or "No especificada"
    obs = body.observaciones.strip() if body.observaciones else None

    with transaction() as conn:
        animal = conn.fetch_one(
            """
            SELECT * FROM ANIMALES
            WHERE id_finca = ?
              AND estado_actual = 'Activo'
              AND (id_animal = ? OR numero_identificador = ?)
            """,
            (id_finca, id_animal, id_animal.strip().lstrip("#")),
        )
        if not animal:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Animal activo no encontrado en tu finca.",
            )

        conn.execute(
            """
            UPDATE ANIMALES
            SET estado_actual = 'Muerto',
                esta_prenada = 0,
                fecha_baja = ?,
                causa_baja = ?,
                observaciones_baja = ?,
                actualizado_en = ?
            WHERE id_animal = ? AND id_finca = ?
            """,
            (fecha_baja, causa, obs, ts, animal["id_animal"], id_finca),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Ganado",
            tipo_accion="Registro de Fallecimiento / Baja por Muerte",
            entidad_afectada="ANIMALES",
            id_entidad_afectada=animal["id_animal"],
            datos={
                "numero_identificador_liberado": animal["numero_identificador"],
                "condicion_fisiologica": animal["condicion_fisiologica"],
                "fecha_fallecimiento": fecha_baja,
                "causa": causa,
                "observaciones": obs,
            },
            id_finca=id_finca,
        )

    return {
        "mensaje": f"Fallecimiento registrado para #{animal['numero_identificador']}. El N° Identificador quedó liberado.",
        "id_animal": animal["id_animal"],
        "numero_identificador_liberado": animal["numero_identificador"],
        "fecha_fallecimiento": fecha_baja,
        "causa": causa,
    }


@router.get("/campo/padron-activo")
def descargar_padron_campo_sqlite(
    since: Optional[int] = Query(default=None, ge=0),
    user=Depends(get_current_user),
):
    id_finca = user.get("id_finca") or "finca-01"
    activos = listar_animales(estado="Activo", condicion=None, id_lote=None, user=user)["animales"]
    if since is not None:
        activos = [a for a in activos if int(a.get("actualizado_en") or 0) >= since]
    razas = listar_razas(user=user)["razas"]
    lotes = listar_lotes(user=user)["lotes"]
    toros_ia = listar_toros_inseminacion(user=user)["toros_inseminacion"]
    cfg = fetch_one("SELECT * FROM CONFIGURACION_FINCA WHERE id_finca = ?", (id_finca,))
    return {
        "sincronizado_en": now_ms(),
        "es_delta": since is not None,
        "configuracion_campo": cfg,
        "catalogo_razas": razas,
        "lotes": lotes,
        "toros_inseminacion": toros_ia,
        "padron_activo": activos,
    }
