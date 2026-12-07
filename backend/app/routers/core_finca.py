import re
import uuid
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status

from ..database import fetch_all, fetch_one, get_connection, now_ms, registrar_auditoria
from ..schemas import ConfiguracionUpdateRequest, CrearAnimalRequest, CrearRazaRequest
from ..security import get_current_user, require_admin

router = APIRouter(prefix="/api/v1", tags=["Configuración, Razas y Censo Bovino"])


def _slugify(text: str) -> str:
    slug = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")
    return slug or f"raza-{uuid.uuid4().hex[:8]}"


@router.get("/configuracion")
def obtener_configuracion(user=Depends(get_current_user)):
    cfg = fetch_one("SELECT * FROM CONFIGURACION_FINCA WHERE id_config = 1")
    tanque = fetch_one("SELECT * FROM TANQUE_LECHE WHERE id_tanque = 'tanque-01'")
    return {"configuracion": cfg, "tanque": tanque}


@router.put("/configuracion")
def actualizar_configuracion(body: ConfiguracionUpdateRequest, admin=Depends(require_admin)):
    ts = now_ms()
    conn = get_connection()
    try:
        conn.execute(
            """
            UPDATE CONFIGURACION_FINCA
            SET nombre_finca = ?, hierro_oficial = ?, proposito_principal = ?,
                ubicacion = ?, capacidad_tanque_litros = ?, precio_ref_leche = ?,
                precio_ref_carne_kg = ?, dias_gestacion_ref = ?,
                dias_alerta_secado = ?, actualizado_en = ?
            WHERE id_config = 1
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
            ),
        )
        conn.execute(
            "UPDATE TANQUE_LECHE SET capacidad_maxima_litros = ?, ultima_actualizacion = ? WHERE id_tanque = 'tanque-01'",
            (body.capacidad_tanque_litros, ts),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Configuración",
            tipo_accion="Actualización de Parámetros de Finca",
            entidad_afectada="CONFIGURACION_FINCA",
            id_entidad_afectada="1",
            datos=body.model_dump(),
        )
    finally:
        conn.close()
    return {"mensaje": "Configuración actualizada y auditada en SQLite Cloud."}


@router.get("/razas")
def listar_razas(user=Depends(get_current_user)):
    razas = fetch_all("SELECT * FROM CATALOGO_RAZAS ORDER BY es_personalizada ASC, nombre_raza ASC")
    for r in razas:
        r["es_personalizada"] = bool(r["es_personalizada"])
    return {"total": len(razas), "razas": razas}


@router.post("/razas", status_code=status.HTTP_201_CREATED)
def crear_raza(body: CrearRazaRequest, admin=Depends(require_admin)):
    nombre = body.nombre_raza.strip()
    if not nombre:
        raise HTTPException(status_code=400, detail="El nombre de la raza no puede estar vacío.")

    existente = fetch_one(
        "SELECT * FROM CATALOGO_RAZAS WHERE LOWER(nombre_raza) = ?", (nombre.lower(),)
    )
    if existente:
        return {"mensaje": "La raza ya existía en el catálogo.", "raza": existente}

    id_raza = _slugify(nombre)
    if fetch_one("SELECT id_raza FROM CATALOGO_RAZAS WHERE id_raza = ?", (id_raza,)):
        id_raza = f"{id_raza}-{uuid.uuid4().hex[:4]}"

    ts = now_ms()
    conn = get_connection()
    try:
        conn.execute(
            "INSERT INTO CATALOGO_RAZAS (id_raza, nombre_raza, es_personalizada, creado_en) VALUES (?, ?, 1, ?)",
            (id_raza, nombre, ts),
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
        )
    finally:
        conn.close()

    return {
        "mensaje": "Nueva raza registrada permanentemente.",
        "raza": {"id_raza": id_raza, "nombre_raza": nombre, "es_personalizada": True},
    }


def _enriquecer_retiros_animales(animales_rows: list) -> list:
    hoy_iso = date.today().isoformat()
    retiros = fetch_all(
        """
        SELECT aes.id_animal,
               MAX(es.fecha_fin_retiro_leche) AS max_retiro_leche,
               MAX(es.fecha_fin_retiro_carne) AS max_retiro_carne
        FROM ANIMAL_EVENTOS_SANITARIOS aes
        JOIN EVENTOS_SANITARIOS es ON es.id_evento_sanitario = aes.id_evento_sanitario
        WHERE aes.retiro_vigente = 1
        GROUP BY aes.id_animal
        """
    )
    mapa_retiros = {r["id_animal"]: r for r in retiros}

    for a in animales_rows:
        info = mapa_retiros.get(a["id_animal"])
        fin_leche = info["max_retiro_leche"] if info else None
        fin_carne = info["max_retiro_carne"] if info else None
        a["esta_prenada"] = bool(a["esta_prenada"])
        a["retiro_leche_hasta"] = fin_leche
        a["retiro_carne_hasta"] = fin_carne
        a["en_retiro_leche"] = bool(fin_leche and fin_leche >= hoy_iso)
        a["en_retiro_carne"] = bool(fin_carne and fin_carne >= hoy_iso)
    return animales_rows


@router.get("/animales")
def listar_animales(
    estado: Optional[str] = "Activo",
    condicion: Optional[str] = None,
    user=Depends(get_current_user),
):
    sql = """
        SELECT a.*, r.nombre_raza,
               m.numero_identificador AS numero_madre,
               p.numero_identificador AS numero_padre
        FROM ANIMALES a
        LEFT JOIN CATALOGO_RAZAS r ON r.id_raza = a.id_raza
        LEFT JOIN ANIMALES m ON m.id_animal = a.id_madre
        LEFT JOIN ANIMALES p ON p.id_animal = a.id_padre
        WHERE 1 = 1
    """
    params = []
    if estado and estado.upper() != "TODOS":
        sql += " AND a.estado_actual = ?"
        params.append(estado)
    if condicion:
        sql += " AND a.condicion_fisiologica = ?"
        params.append(condicion)
    sql += " ORDER BY a.numero_identificador ASC"

    rows = fetch_all(sql, tuple(params))
    return {"total": len(rows), "animales": _enriquecer_retiros_animales(rows)}


@router.get("/animales/{id_animal}")
def obtener_hoja_vida_animal(id_animal: str, user=Depends(get_current_user)):
    animal = fetch_one(
        """
        SELECT a.*, r.nombre_raza,
               m.numero_identificador AS numero_madre, m.nombre_alias AS nombre_madre,
               p.numero_identificador AS numero_padre, p.nombre_alias AS nombre_padre
        FROM ANIMALES a
        LEFT JOIN CATALOGO_RAZAS r ON r.id_raza = a.id_raza
        LEFT JOIN ANIMALES m ON m.id_animal = a.id_madre
        LEFT JOIN ANIMALES p ON p.id_animal = a.id_padre
        WHERE a.id_animal = ? OR (a.numero_identificador = ? AND a.estado_actual = 'Activo')
        """,
        (id_animal, id_animal),
    )
    if not animal:
        raise HTTPException(status_code=404, detail="Animal no encontrado.")

    animal = _enriquecer_retiros_animales([animal])[0]
    aid = animal["id_animal"]

    ordenos = fetch_all(
        "SELECT * FROM REGISTROS_ORDENO WHERE id_animal = ? ORDER BY fecha_hora DESC LIMIT 10",
        (aid,),
    )
    pesajes = fetch_all(
        "SELECT * FROM REGISTROS_PESAJE WHERE id_animal = ? ORDER BY fecha_pesaje DESC LIMIT 10",
        (aid,),
    )
    sanidad = fetch_all(
        """
        SELECT es.*
        FROM ANIMAL_EVENTOS_SANITARIOS aes
        JOIN EVENTOS_SANITARIOS es ON es.id_evento_sanitario = aes.id_evento_sanitario
        WHERE aes.id_animal = ?
        ORDER BY es.fecha_aplicacion DESC LIMIT 10
        """,
        (aid,),
    )
    reproduccion = fetch_all(
        "SELECT * FROM EVENTOS_REPRODUCTIVOS WHERE id_hembra = ? ORDER BY fecha_evento DESC LIMIT 10",
        (aid,),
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
    numero = body.numero_identificador.strip().lstrip("#")
    duplicado = fetch_one(
        "SELECT id_animal, nombre_alias FROM ANIMALES WHERE numero_identificador = ? AND estado_actual = 'Activo'",
        (numero,),
    )
    if duplicado:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"El N° Identificador #{numero} ya está en uso por '{duplicado['nombre_alias']}' en el censo activo.",
        )

    raza = fetch_one("SELECT id_raza FROM CATALOGO_RAZAS WHERE id_raza = ?", (body.id_raza,))
    if not raza:
        raise HTTPException(status_code=400, detail=f"La raza '{body.id_raza}' no existe en CATALOGO_RAZAS.")

    cfg = fetch_one("SELECT hierro_oficial FROM CONFIGURACION_FINCA WHERE id_config = 1")
    hierro = (body.hierro or "").strip() or (cfg["hierro_oficial"] if cfg else "Hierro Oficial")

    # Regla de negocio: preñez solo en hembras reproductoras
    etapas_no_prenables = {"Becerro", "Becerra", "Maute", "Mauta", "Novillo", "Novillo / Torete", "Toro", "Toro Reproductor"}
    if body.sexo == "Macho" or body.condicion_fisiologica in etapas_no_prenables:
        prenada_int = 0
    elif body.condicion_fisiologica in {"Vaca escotera", "Vaca seca"}:
        prenada_int = 1
    else:
        prenada_int = 1 if body.esta_prenada else 0

    id_madre = None
    if body.numero_madre:
        m = fetch_one(
            "SELECT id_animal FROM ANIMALES WHERE numero_identificador = ? OR id_animal = ?",
            (body.numero_madre.strip().lstrip("#"), body.numero_madre.strip()),
        )
        if m:
            id_madre = m["id_animal"]

    id_padre = None
    if body.numero_padre:
        p = fetch_one(
            "SELECT id_animal FROM ANIMALES WHERE numero_identificador = ? OR id_animal = ?",
            (body.numero_padre.strip().lstrip("#"), body.numero_padre.strip()),
        )
        if p:
            id_padre = p["id_animal"]

    id_animal = (body.id_animal or "").strip() or f"ani-{uuid.uuid4()}"
    ts = now_ms()

    conn = get_connection()
    try:
        conn.execute(
            """
            INSERT INTO ANIMALES (
                id_animal, numero_identificador, hierro, nombre_alias, sexo,
                id_raza, proposito, condicion_fisiologica, esta_prenada,
                id_madre, id_padre, peso_actual_kg, estado_actual, creado_en, actualizado_en
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'Activo', ?, ?)
            """,
            (
                id_animal,
                numero,
                hierro,
                body.nombre_alias.strip(),
                body.sexo,
                body.id_raza,
                body.proposito,
                body.condicion_fisiologica,
                prenada_int,
                id_madre,
                id_padre,
                body.peso_actual_kg,
                ts,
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
                "condicion_fisiologica": body.condicion_fisiologica,
                "peso_actual_kg": body.peso_actual_kg,
            },
        )
    finally:
        conn.close()

    return {
        "mensaje": f"Animal #{numero} ({body.nombre_alias}) incorporado al censo activo.",
        "id_animal": id_animal,
        "numero_identificador": numero,
    }


@router.get("/campo/padron-activo")
def descargar_padron_campo_sqlite(user=Depends(get_current_user)):
    """Paquete ligero para sincronizar las tablas SQLite locales del teléfono (cache_padron_activo y cache_referencia_resumen)."""
    activos = listar_animales(estado="Activo", condicion=None, user=user)["animales"]
    razas = listar_razas(user=user)["razas"]
    cfg = fetch_one("SELECT * FROM CONFIGURACION_FINCA WHERE id_config = 1")
    return {
        "sincronizado_en": now_ms(),
        "configuracion_campo": cfg,
        "catalogo_razas": razas,
        "padron_activo": activos,
    }
