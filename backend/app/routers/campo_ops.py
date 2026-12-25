import uuid
from datetime import date, datetime, timedelta
from typing import Dict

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
    OrdenoCampoRequest,
    PesajeCampoRequest,
    ReproduccionCampoRequest,
    SanidadCampoRequest,
    SincronizarLoteRequest,
)
from ..security import get_current_user

router = APIRouter(
    prefix="/api/v1/campo",
    tags=["Operaciones de Campo (Multi-Finca + Cola Offline FIFO)"],
)


def _tanque_id_for_finca(id_finca: str) -> str:
    return "tanque-01" if id_finca == "finca-01" else f"tanque-{id_finca}"


def _parse_iso_date(val: str) -> date:
    clean = val.strip()
    if "T" in clean:
        return datetime.fromisoformat(clean.replace("Z", "+00:00")).date()
    return date.fromisoformat(clean[:10])


def _resolver_animal(
    id_animal: str = None,
    numero_id: str = None,
    id_finca: str = "finca-01",
    conn=None,
) -> Dict:
    getter = conn.fetch_one if conn is not None else fetch_one
    if id_animal:
        a = getter(
            "SELECT * FROM ANIMALES WHERE id_animal = ? AND id_finca = ?",
            (id_animal, id_finca),
        )
        if a:
            return a
    if numero_id:
        clean = numero_id.strip().lstrip("#")
        a = getter(
            "SELECT * FROM ANIMALES WHERE id_finca = ? AND numero_identificador = ? AND estado_actual = 'Activo'",
            (id_finca, clean),
        )
        if a:
            return a
    raise HTTPException(
        status_code=404,
        detail=f"No se encontró animal activo ({id_animal or numero_id}) en tu finca.",
    )


@router.get("/ordenos")
def listar_ordenos(
    limit: int = Query(default=50, ge=1, le=200),
    user=Depends(get_current_user),
):
    id_finca = user.get("id_finca") or "finca-01"
    rows = fetch_all(
        """
        SELECT ro.*, a.numero_identificador, a.nombre_alias, u.nombre_completo AS nombre_usuario
        FROM REGISTROS_ORDENO ro
        JOIN ANIMALES a ON a.id_animal = ro.id_animal
        JOIN USUARIOS u ON u.id_usuario = ro.id_usuario
        WHERE ro.id_finca = ?
        ORDER BY ro.creado_en DESC LIMIT ?
        """,
        (id_finca, limit),
    )
    for r in rows:
        r["es_descarte"] = bool(r["es_descarte"])
    return {"total": len(rows), "ordenos": rows}


@router.post("/ordenos", status_code=status.HTTP_201_CREATED)
def registrar_ordeno(body: OrdenoCampoRequest, user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    tanque_finca = _tanque_id_for_finca(id_finca)
    fecha_ord = _parse_iso_date(body.fecha_hora).isoformat()
    id_ordeno = f"ord-{uuid.uuid4()}"
    ts = now_ms()
    origen = (
        "OFFLINE_SINCRONIZADO"
        if body.origen_conectividad == "OFFLINE_SINCRONIZADO"
        else "ONLINE_DIRECTO"
    )

    try:
        with transaction() as conn:
            previo = conn.fetch_one(
                "SELECT * FROM REGISTROS_ORDENO WHERE clave_envio_origen = ?",
                (body.clave_envio_origen,),
            )
            if previo:
                return {"idempotente": True, "mensaje": "Ordeño ya procesado previamente.", "ordeno": previo}

            animal = _resolver_animal(body.id_animal, body.numero_identificador, id_finca=id_finca, conn=conn)
            retiro = conn.fetch_one(
                """
                SELECT MAX(es.fecha_fin_retiro_leche) AS max_fin
                FROM ANIMAL_EVENTOS_SANITARIOS aes
                JOIN EVENTOS_SANITARIOS es ON es.id_evento_sanitario = aes.id_evento_sanitario
                WHERE aes.id_animal = ? AND aes.retiro_vigente = 1
                """,
                (animal["id_animal"],),
            )
            en_retiro = bool(retiro and retiro["max_fin"] and retiro["max_fin"] >= fecha_ord)
            es_descarte = 1 if en_retiro else 0
            id_tanque = None if en_retiro else tanque_finca

            conn.execute(
                """
                INSERT INTO REGISTROS_ORDENO (
                    id_ordeno, id_finca, clave_envio_origen, id_animal, fecha_hora, jornada,
                    cantidad_litros, es_descarte, id_tanque, id_usuario, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    id_ordeno,
                    id_finca,
                    body.clave_envio_origen,
                    animal["id_animal"],
                    body.fecha_hora,
                    body.jornada,
                    body.cantidad_litros,
                    es_descarte,
                    id_tanque,
                    user["id_usuario"],
                    ts,
                ),
            )
            registrar_auditoria(
                conn,
                id_usuario=user["id_usuario"],
                rol_momento=user["rol"],
                modulo="Ordeño",
                tipo_accion="Descarte por Retiro Sanitario" if en_retiro else "Registro de Ordeño Diario",
                entidad_afectada="REGISTROS_ORDENO",
                id_entidad_afectada=id_ordeno,
                datos={
                    "numero_identificador": animal["numero_identificador"],
                    "jornada": body.jornada,
                    "cantidad_litros": body.cantidad_litros,
                    "es_descarte": bool(es_descarte),
                },
                id_finca=id_finca,
                origen_conectividad=origen,
                fecha_hora_campo=body.fecha_hora_campo,
            )
            tanque = conn.fetch_one(
                "SELECT litros_disponibles FROM TANQUE_LECHE WHERE id_tanque = ?",
                (tanque_finca,),
            )
    except HTTPException:
        raise
    except Exception as exc:
        if is_unique_violation(exc):
            previo = fetch_one(
                "SELECT * FROM REGISTROS_ORDENO WHERE clave_envio_origen = ?",
                (body.clave_envio_origen,),
            )
            if previo:
                return {"idempotente": True, "mensaje": "Ordeño ya procesado previamente.", "ordeno": previo}
        raise

    return {
        "id_ordeno": id_ordeno,
        "es_descarte": bool(es_descarte),
        "litros_tanque_actual": tanque["litros_disponibles"] if tanque else 0.0,
        "mensaje": (
            f"ALERTA SANITARIA: {body.cantidad_litros} L enviados a DESCARTE (animal #{animal['numero_identificador']} en retiro)."
            if en_retiro
            else f"Ordeño registrado: +{body.cantidad_litros} L sumados al tanque."
        ),
    }


@router.get("/pesajes")
def listar_pesajes(
    limit: int = Query(default=50, ge=1, le=200),
    user=Depends(get_current_user),
):
    id_finca = user.get("id_finca") or "finca-01"
    rows = fetch_all(
        """
        SELECT rp.*, a.numero_identificador, a.nombre_alias, a.condicion_fisiologica,
               u.nombre_completo AS nombre_usuario
        FROM REGISTROS_PESAJE rp
        JOIN ANIMALES a ON a.id_animal = rp.id_animal
        JOIN USUARIOS u ON u.id_usuario = rp.id_usuario
        WHERE rp.id_finca = ?
        ORDER BY rp.creado_en DESC LIMIT ?
        """,
        (id_finca, limit),
    )
    return {"total": len(rows), "pesajes": rows}


def _promover_condicion_por_peso(sexo: str, condicion_actual: str, peso_kg: float) -> str:
    """
    Promueve automáticamente la condición fisiológica de animales en crecimiento según su peso vivo.
    Nunca degrada una etapa ni altera etapas adultas reproductivas (Vaca parida, Vaca escotera, Toro Reproductor).
    """
    cond = (condicion_actual or "").strip()
    if cond == "Vaca seca":
        cond = "Vaca escotera"
    elif cond == "Novilla de vientre":
        cond = "Novilla"

    if sexo == "Hembra":
        if cond == "Becerra":
            if peso_kg > 300.0:
                return "Novilla"
            if peso_kg >= 180.0:
                return "Mauta"
        elif cond == "Mauta" and peso_kg > 300.0:
            return "Novilla"
        return cond

    # Machos
    if cond == "Becerro":
        if peso_kg >= 450.0:
            return "Toro"
        if peso_kg >= 300.0:
            return "Novillo / Torete"
        if peso_kg >= 180.0:
            return "Maute"
    elif cond == "Maute":
        if peso_kg >= 450.0:
            return "Toro"
        if peso_kg >= 300.0:
            return "Novillo / Torete"
    elif cond in {"Novillo", "Novillo / Torete"} and peso_kg >= 450.0:
        return "Toro"
    return cond


@router.post("/pesajes", status_code=status.HTTP_201_CREATED)
def registrar_pesaje(body: PesajeCampoRequest, user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    id_pesaje = f"pes-{uuid.uuid4()}"
    ts = now_ms()
    origen = (
        "OFFLINE_SINCRONIZADO"
        if body.origen_conectividad == "OFFLINE_SINCRONIZADO"
        else "ONLINE_DIRECTO"
    )
    condicion_anterior = ""
    condicion_nueva = ""

    try:
        with transaction() as conn:
            previo_idem = conn.fetch_one(
                "SELECT * FROM REGISTROS_PESAJE WHERE clave_envio_origen = ?",
                (body.clave_envio_origen,),
            )
            if previo_idem:
                return {"idempotente": True, "pesaje": previo_idem}

            animal = _resolver_animal(body.id_animal, body.numero_identificador, id_finca=id_finca, conn=conn)
            ultimo_pesaje = conn.fetch_one(
                "SELECT peso_kg, fecha_pesaje FROM REGISTROS_PESAJE WHERE id_animal = ? AND id_finca = ? ORDER BY fecha_pesaje DESC, creado_en DESC LIMIT 1",
                (animal["id_animal"], id_finca),
            )

            peso_previo = float(ultimo_pesaje["peso_kg"]) if ultimo_pesaje else float(animal["peso_actual_kg"])
            if ultimo_pesaje:
                d_prev = _parse_iso_date(ultimo_pesaje["fecha_pesaje"])
                d_curr = _parse_iso_date(body.fecha_pesaje)
                dias = max(1, (d_curr - d_prev).days)
            else:
                dias = 30

            gdp = round((body.peso_kg - peso_previo) / dias, 3)
            if not ultimo_pesaje and abs(body.peso_kg - peso_previo) < 0.01:
                desempeno = "Inicial"
                gdp = 0.0
            elif gdp >= 0.60:
                desempeno = "Excelente"
            elif gdp >= 0.30:
                desempeno = "Normal"
            else:
                desempeno = "Estancado"

            condicion_anterior = animal["condicion_fisiologica"]
            condicion_nueva = _promover_condicion_por_peso(
                animal["sexo"], condicion_anterior, body.peso_kg
            )

            conn.execute(
                """
                INSERT INTO REGISTROS_PESAJE (
                    id_pesaje, id_finca, clave_envio_origen, id_animal, fecha_pesaje,
                    peso_kg, peso_previo_kg, dias_transcurridos, gdp_kg_dia,
                    desempeno, id_usuario, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    id_pesaje,
                    id_finca,
                    body.clave_envio_origen,
                    animal["id_animal"],
                    body.fecha_pesaje[:10],
                    body.peso_kg,
                    peso_previo,
                    dias,
                    gdp,
                    desempeno,
                    user["id_usuario"],
                    ts,
                ),
            )
            conn.execute(
                "UPDATE ANIMALES SET peso_actual_kg = ?, condicion_fisiologica = ?, actualizado_en = ? WHERE id_animal = ? AND id_finca = ?",
                (body.peso_kg, condicion_nueva, ts, animal["id_animal"], id_finca),
            )
            registrar_auditoria(
                conn,
                id_usuario=user["id_usuario"],
                rol_momento=user["rol"],
                modulo="Pesaje",
                tipo_accion="Pesaje en Manga (GDP)",
                entidad_afectada="REGISTROS_PESAJE",
                id_entidad_afectada=id_pesaje,
                datos={
                    "numero_identificador": animal["numero_identificador"],
                    "peso_kg": body.peso_kg,
                    "gdp_kg_dia": gdp,
                    "desempeno": desempeno,
                    "condicion_anterior": condicion_anterior,
                    "condicion_actualizada": condicion_nueva,
                },
                id_finca=id_finca,
                origen_conectividad=origen,
                fecha_hora_campo=body.fecha_hora_campo,
            )
    except HTTPException:
        raise
    except Exception as exc:
        if is_unique_violation(exc):
            previo_idem = fetch_one(
                "SELECT * FROM REGISTROS_PESAJE WHERE clave_envio_origen = ?",
                (body.clave_envio_origen,),
            )
            if previo_idem:
                return {"idempotente": True, "pesaje": previo_idem}
        raise

    return {
        "id_pesaje": id_pesaje,
        "peso_kg": body.peso_kg,
        "peso_previo_kg": peso_previo,
        "dias_transcurridos": dias,
        "gdp_kg_dia": gdp,
        "desempeno": desempeno,
        "condicion_anterior": condicion_anterior,
        "condicion_actualizada": condicion_nueva,
        "cambio_condicion": condicion_nueva != condicion_anterior,
    }


@router.get("/sanidad")
def listar_eventos_sanitarios(
    limit: int = Query(default=50, ge=1, le=200),
    user=Depends(get_current_user),
):
    id_finca = user.get("id_finca") or "finca-01"
    rows = fetch_all(
        """
        SELECT es.*, aes.id_animal, aes.retiro_vigente,
               a.numero_identificador, a.nombre_alias, u.nombre_completo AS nombre_usuario
        FROM ANIMAL_EVENTOS_SANITARIOS aes
        JOIN EVENTOS_SANITARIOS es ON es.id_evento_sanitario = aes.id_evento_sanitario
        JOIN ANIMALES a ON a.id_animal = aes.id_animal
        JOIN USUARIOS u ON u.id_usuario = es.id_usuario
        WHERE es.id_finca = ?
        ORDER BY es.creado_en DESC LIMIT ?
        """,
        (id_finca, limit),
    )
    return {"total": len(rows), "eventos_sanitarios": rows}


@router.post("/sanidad", status_code=status.HTTP_201_CREATED)
def registrar_evento_sanitario(body: SanidadCampoRequest, user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    f_ap = _parse_iso_date(body.fecha_aplicacion)
    f_fin_leche = (f_ap + timedelta(days=body.dias_retiro_leche)).isoformat()
    f_fin_carne = (f_ap + timedelta(days=body.dias_retiro_carne)).isoformat()
    tiene_retiro = 1 if (body.dias_retiro_leche > 0 or body.dias_retiro_carne > 0) else 0

    id_ev = f"san-{uuid.uuid4()}"
    ts = now_ms()
    origen = (
        "OFFLINE_SINCRONIZADO"
        if body.origen_conectividad == "OFFLINE_SINCRONIZADO"
        else "ONLINE_DIRECTO"
    )

    try:
        with transaction() as conn:
            previo = conn.fetch_one(
                "SELECT * FROM EVENTOS_SANITARIOS WHERE clave_envio_origen = ?",
                (body.clave_envio_origen,),
            )
            if previo:
                return {"idempotente": True, "evento_sanitario": previo}

            animales_obj = []
            if body.ids_animales:
                for aid in body.ids_animales:
                    animales_obj.append(_resolver_animal(aid, aid, id_finca=id_finca, conn=conn))
            elif body.numero_identificador:
                animales_obj.append(_resolver_animal(None, body.numero_identificador, id_finca=id_finca, conn=conn))
            else:
                raise HTTPException(status_code=400, detail="Debes indicar al menos un animal tratado.")

            conn.execute(
                """
                INSERT INTO EVENTOS_SANITARIOS (
                    id_evento_sanitario, id_finca, clave_envio_origen, tipo_evento, producto_usado,
                    dias_retiro_leche, dias_retiro_carne, fecha_aplicacion,
                    fecha_fin_retiro_leche, fecha_fin_retiro_carne,
                    dosis_via, responsable_sanitario, id_usuario, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    id_ev,
                    id_finca,
                    body.clave_envio_origen,
                    body.tipo_evento,
                    body.producto_usado.strip(),
                    body.dias_retiro_leche,
                    body.dias_retiro_carne,
                    f_ap.isoformat(),
                    f_fin_leche,
                    f_fin_carne,
                    body.dosis_via,
                    body.responsable_sanitario or user["nombre_completo"],
                    user["id_usuario"],
                    ts,
                ),
            )
            for a in animales_obj:
                conn.execute(
                    """
                    INSERT INTO ANIMAL_EVENTOS_SANITARIOS (id, id_animal, id_evento_sanitario, retiro_vigente)
                    VALUES (?, ?, ?, ?)
                    """,
                    (f"aes-{uuid.uuid4()}", a["id_animal"], id_ev, tiene_retiro),
                )
            registrar_auditoria(
                conn,
                id_usuario=user["id_usuario"],
                rol_momento=user["rol"],
                modulo="Sanidad",
                tipo_accion="Tratamiento con Retiro Activo" if tiene_retiro else "Evento Sanitario",
                entidad_afectada="EVENTOS_SANITARIOS",
                id_entidad_afectada=id_ev,
                datos={
                    "animales": [a["numero_identificador"] for a in animales_obj],
                    "producto_usado": body.producto_usado.strip(),
                    "fecha_fin_retiro_leche": f_fin_leche,
                    "fecha_fin_retiro_carne": f_fin_carne,
                },
                id_finca=id_finca,
                origen_conectividad=origen,
                fecha_hora_campo=body.fecha_hora_campo,
            )
    except HTTPException:
        raise
    except Exception as exc:
        if is_unique_violation(exc):
            previo = fetch_one(
                "SELECT * FROM EVENTOS_SANITARIOS WHERE clave_envio_origen = ?",
                (body.clave_envio_origen,),
            )
            if previo:
                return {"idempotente": True, "evento_sanitario": previo}
        raise

    return {
        "id_evento_sanitario": id_ev,
        "fecha_fin_retiro_leche": f_fin_leche,
        "fecha_fin_retiro_carne": f_fin_carne,
        "retiro_activo": bool(tiene_retiro),
    }


@router.get("/reproduccion")
def listar_eventos_reproductivos(
    limit: int = Query(default=50, ge=1, le=200),
    user=Depends(get_current_user),
):
    id_finca = user.get("id_finca") or "finca-01"
    rows = fetch_all(
        """
        SELECT er.*, h.numero_identificador AS numero_hembra, h.nombre_alias AS nombre_hembra,
               m.numero_identificador AS numero_macho, m.nombre_alias AS nombre_macho,
               tia.codigo_pajuela AS codigo_toro_ia, tia.nombre_toro AS nombre_toro_ia,
               c.numero_identificador AS numero_cria, u.nombre_completo AS nombre_usuario
        FROM EVENTOS_REPRODUCTIVOS er
        JOIN ANIMALES h ON h.id_animal = er.id_hembra
        LEFT JOIN ANIMALES m ON m.id_animal = er.id_macho
        LEFT JOIN TOROS_INSEMINACION tia ON tia.id_toro_ia = er.id_toro_inseminacion
        LEFT JOIN ANIMALES c ON c.id_animal = er.id_cria_generada
        JOIN USUARIOS u ON u.id_usuario = er.id_usuario
        WHERE er.id_finca = ?
        ORDER BY er.creado_en DESC LIMIT ?
        """,
        (id_finca, limit),
    )
    return {"total": len(rows), "eventos_reproductivos": rows}


@router.post("/reproduccion", status_code=status.HTTP_201_CREATED)
def registrar_evento_reproductivo(body: ReproduccionCampoRequest, user=Depends(get_current_user)):
    id_finca = user.get("id_finca") or "finca-01"
    f_ev = _parse_iso_date(body.fecha_evento)
    id_repro = f"rep-{uuid.uuid4()}"
    ts = now_ms()
    origen = (
        "OFFLINE_SINCRONIZADO"
        if body.origen_conectividad == "OFFLINE_SINCRONIZADO"
        else "ONLINE_DIRECTO"
    )

    try:
        with transaction() as conn:
            previo = conn.fetch_one(
                "SELECT * FROM EVENTOS_REPRODUCTIVOS WHERE clave_envio_origen = ?",
                (body.clave_envio_origen,),
            )
            if previo:
                return {"idempotente": True, "evento_reproductivo": previo}

            hembra = _resolver_animal(body.id_hembra, body.numero_hembra, id_finca=id_finca, conn=conn)
            if hembra["sexo"] != "Hembra":
                raise HTTPException(
                    status_code=400,
                    detail="Solo las hembras pueden registrar eventos reproductivos.",
                )

            cfg = conn.fetch_one("SELECT * FROM CONFIGURACION_FINCA WHERE id_finca = ?", (id_finca,))
            dias_gest = int(cfg["dias_gestacion_ref"]) if cfg else 283
            dias_sec = int(cfg["dias_alerta_secado"]) if cfg else 60

            f_parto_est = None
            f_secado_est = None

            id_macho = None
            if body.id_macho or body.numero_macho:
                try:
                    macho_obj = _resolver_animal(body.id_macho, body.numero_macho, id_finca=id_finca, conn=conn)
                    id_macho = macho_obj["id_animal"]
                except HTTPException:
                    id_macho = None

            id_toro_ia = None
            if body.id_toro_inseminacion:
                tia_row = conn.fetch_one(
                    "SELECT id_toro_ia FROM TOROS_INSEMINACION WHERE id_finca = ? AND (id_toro_ia = ? OR LOWER(codigo_pajuela) = LOWER(?))",
                    (id_finca, body.id_toro_inseminacion.strip(), body.id_toro_inseminacion.strip()),
                )
                if tia_row:
                    id_toro_ia = tia_row["id_toro_ia"]

            tipo_servicio = (body.tipo_servicio or "").strip() or (
                "Inseminación Artificial" if id_toro_ia else ("Monta Natural" if id_macho else None)
            )

            nueva_condicion_madre = hembra["condicion_fisiologica"]
            if nueva_condicion_madre == "Vaca seca":
                nueva_condicion_madre = "Vaca escotera"
            elif nueva_condicion_madre == "Novilla de vientre":
                nueva_condicion_madre = "Novilla"

            nueva_prenada_madre = int(hembra["esta_prenada"])
            fecha_srv_madre = hembra.get("fecha_ultimo_servicio")
            tipo_srv_madre = hembra.get("tipo_servicio_actual")
            padrote_madre = hembra.get("id_padrote_actual")
            toro_ia_madre = hembra.get("id_toro_inseminacion_actual")
            fecha_parto_madre = hembra.get("fecha_ultimo_parto")
            id_cria_generada = None
            num_cria = None

            if body.tipo_evento in {"Inseminación / Monta", "Diagnóstico Preñez"}:
                if "vacía" in body.resultado.lower() or "negativ" in body.resultado.lower():
                    nueva_prenada_madre = 0
                    fecha_srv_madre = None
                    tipo_srv_madre = None
                    padrote_madre = None
                    toro_ia_madre = None
                else:
                    nueva_prenada_madre = 1
                    f_p = f_ev + timedelta(days=dias_gest)
                    f_parto_est = f_p.isoformat()
                    f_secado_est = (f_p - timedelta(days=dias_sec)).isoformat()
                    if body.tipo_evento == "Inseminación / Monta" or not fecha_srv_madre:
                        fecha_srv_madre = f_ev.isoformat()
                    if tipo_servicio:
                        tipo_srv_madre = tipo_servicio
                    if id_macho:
                        padrote_madre = id_macho
                    if id_toro_ia:
                        toro_ia_madre = id_toro_ia
            elif body.tipo_evento == "Secado":
                nueva_condicion_madre = "Vaca escotera"
                nueva_prenada_madre = 1
            elif body.tipo_evento == "Aborto":
                nueva_prenada_madre = 0
                fecha_srv_madre = None
                tipo_srv_madre = None
                padrote_madre = None
                toro_ia_madre = None
            elif body.tipo_evento == "Parto":
                if not body.datos_cria:
                    raise HTTPException(
                        status_code=400,
                        detail="Al registrar un Parto debes enviar 'datos_cria' para dar de alta al becerro/a.",
                    )
                num_cria = body.datos_cria.numero_identificador.strip().lstrip("#")
                dup = conn.fetch_one(
                    "SELECT id_animal FROM ANIMALES WHERE id_finca = ? AND numero_identificador = ? AND estado_actual = 'Activo'",
                    (id_finca, num_cria),
                )
                if dup:
                    if origen == "OFFLINE_SINCRONIZADO":
                        num_cria = f"{num_cria}-PEND-{uuid.uuid4().hex[:3].upper()}"
                    else:
                        raise HTTPException(
                            status_code=409,
                            detail=f"El N° Identificador #{num_cria} de la cría ya existe en el censo activo de tu finca.",
                        )
                candidato_id = (body.datos_cria.id_animal or "").strip()
                if candidato_id and not conn.fetch_one(
                    "SELECT id_animal FROM ANIMALES WHERE id_animal = ?", (candidato_id,)
                ):
                    id_cria_generada = candidato_id
                else:
                    id_cria_generada = f"ani-{uuid.uuid4()}"
                nueva_condicion_madre = "Vaca parida"
                nueva_prenada_madre = 0
                fecha_parto_madre = f_ev.isoformat()
                fecha_srv_madre = None
                tipo_srv_madre = None
                padrote_madre = None
                toro_ia_madre = None

            if id_cria_generada and body.datos_cria and num_cria:
                hierro_cria = (body.datos_cria.hierro or "").strip() or (
                    cfg["hierro_oficial"] if cfg else hembra["hierro"]
                )
                cond_cria = "Becerro" if body.datos_cria.sexo == "Macho" else "Becerra"
                raza_row = conn.fetch_one(
                    "SELECT id_raza FROM CATALOGO_RAZAS WHERE (id_finca IS NULL OR id_finca = ?) AND (id_raza = ? OR LOWER(nombre_raza) = LOWER(?))",
                    (id_finca, body.datos_cria.id_raza, body.datos_cria.id_raza),
                )
                id_raza_final = raza_row["id_raza"] if raza_row else hembra["id_raza"]
                id_lote_cria = (body.datos_cria.id_lote or "").strip() or hembra.get("id_lote")
                conn.execute(
                    """
                    INSERT INTO ANIMALES (
                        id_animal, id_finca, numero_identificador, hierro, nombre_alias, sexo,
                        fecha_nacimiento, id_raza, id_lote, proposito, condicion_fisiologica, esta_prenada,
                        id_madre, id_padre, peso_actual_kg, estado_actual, creado_en, actualizado_en
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'Doble Propósito', ?, 0, ?, ?, ?, 'Activo', ?, ?)
                    """,
                    (
                        id_cria_generada,
                        id_finca,
                        num_cria,
                        hierro_cria,
                        body.datos_cria.nombre_alias.strip(),
                        body.datos_cria.sexo,
                        f_ev.isoformat(),
                        id_raza_final,
                        id_lote_cria,
                        cond_cria,
                        hembra["id_animal"],
                        id_macho or hembra.get("id_padrote_actual"),
                        body.datos_cria.peso_nacer_kg,
                        ts,
                        ts,
                    ),
                )

            conn.execute(
                """
                INSERT INTO EVENTOS_REPRODUCTIVOS (
                    id_evento_reproductivo, id_finca, clave_envio_origen, id_hembra, tipo_evento,
                    tipo_servicio, id_macho, id_toro_inseminacion, fecha_evento, resultado,
                    fecha_estimada_parto, fecha_alerta_secado, id_cria_generada, observaciones,
                    id_usuario, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    id_repro,
                    id_finca,
                    body.clave_envio_origen,
                    hembra["id_animal"],
                    body.tipo_evento,
                    tipo_servicio,
                    id_macho,
                    id_toro_ia,
                    f_ev.isoformat(),
                    body.resultado,
                    f_parto_est,
                    f_secado_est,
                    id_cria_generada,
                    body.observaciones,
                    user["id_usuario"],
                    ts,
                ),
            )

            conn.execute(
                """
                UPDATE ANIMALES
                SET condicion_fisiologica = ?,
                    esta_prenada = ?,
                    fecha_ultimo_servicio = ?,
                    tipo_servicio_actual = ?,
                    id_padrote_actual = ?,
                    id_toro_inseminacion_actual = ?,
                    fecha_ultimo_parto = ?,
                    actualizado_en = ?
                WHERE id_animal = ? AND id_finca = ?
                """,
                (
                    nueva_condicion_madre,
                    nueva_prenada_madre,
                    fecha_srv_madre,
                    tipo_srv_madre,
                    padrote_madre,
                    toro_ia_madre,
                    fecha_parto_madre,
                    ts,
                    hembra["id_animal"],
                    id_finca,
                ),
            )

            registrar_auditoria(
                conn,
                id_usuario=user["id_usuario"],
                rol_momento=user["rol"],
                modulo="Reproducción",
                tipo_accion="Parto y Alta Automática de Cría" if id_cria_generada else body.tipo_evento,
                entidad_afectada="EVENTOS_REPRODUCTIVOS",
                id_entidad_afectada=id_repro,
                datos={
                    "madre": hembra["numero_identificador"],
                    "tipo_evento": body.tipo_evento,
                    "id_cria_generada": id_cria_generada,
                },
                id_finca=id_finca,
                origen_conectividad=origen,
                fecha_hora_campo=body.fecha_hora_campo,
            )
    except HTTPException:
        raise
    except Exception as exc:
        if is_unique_violation(exc):
            previo = fetch_one(
                "SELECT * FROM EVENTOS_REPRODUCTIVOS WHERE clave_envio_origen = ?",
                (body.clave_envio_origen,),
            )
            if previo:
                return {"idempotente": True, "evento_reproductivo": previo}
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Conflicto de unicidad al registrar el evento reproductivo o la cría.",
            )
        raise

    return {
        "id_evento_reproductivo": id_repro,
        "id_cria_generada": id_cria_generada,
        "condicion_madre_actualizada": nueva_condicion_madre,
        "fecha_estimada_parto": f_parto_est,
        "fecha_alerta_secado": f_secado_est,
    }


@router.post("/sincronizar-lote")
def sincronizar_cola_offline_fifo(body: SincronizarLoteRequest, user=Depends(get_current_user)):
    """Procesa en estricto orden cronológico FIFO la cola de envíos capturados sin señal en el teléfono."""
    resultados = []
    for item in body.operaciones:
        payload = {
            **item.payload,
            "clave_envio_origen": item.clave_envio_origen,
            "origen_conectividad": "OFFLINE_SINCRONIZADO",
            "fecha_hora_campo": item.fecha_hora_captura,
        }
        try:
            if item.tipo_operacion == "ORDENO":
                res = registrar_ordeno(OrdenoCampoRequest(**payload), user=user)
            elif item.tipo_operacion == "PESAJE":
                res = registrar_pesaje(PesajeCampoRequest(**payload), user=user)
            elif item.tipo_operacion == "SANIDAD":
                res = registrar_evento_sanitario(SanidadCampoRequest(**payload), user=user)
            elif item.tipo_operacion == "REPRODUCCION":
                res = registrar_evento_reproductivo(ReproduccionCampoRequest(**payload), user=user)
            else:
                raise ValueError(f"Tipo no soportado: {item.tipo_operacion}")
            resultados.append(
                {"clave_envio_origen": item.clave_envio_origen, "estado": "SINCRONIZADO", "detalle": res}
            )
        except Exception as exc:
            detail = getattr(exc, "detail", str(exc))
            resultados.append(
                {"clave_envio_origen": item.clave_envio_origen, "estado": "REQUIERE_REVISION", "error": detail}
            )

    return {"procesados": len(resultados), "resultados": resultados}
