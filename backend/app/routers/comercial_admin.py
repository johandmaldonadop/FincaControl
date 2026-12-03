import json
import uuid
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status

from ..database import fetch_all, fetch_one, get_connection, now_ms, registrar_auditoria
from ..schemas import (
    TransaccionFinancieraRequest,
    VentaCanalRequest,
    VentaLecheRequest,
)
from ..security import require_admin

router = APIRouter(prefix="/api/v1", tags=["Ventas, Finanzas, Resumen Admin y Auditoría"])


@router.get("/ventas/leche")
def listar_ventas_leche(admin=Depends(require_admin)):
    rows = fetch_all(
        """
        SELECT vl.*, u.nombre_completo AS nombre_usuario
        FROM VENTAS_LECHE vl
        JOIN USUARIOS u ON u.id_usuario = vl.id_usuario
        ORDER BY vl.creado_en DESC
        """
    )
    return {"total": len(rows), "ventas_leche": rows}


@router.post("/ventas/leche", status_code=status.HTTP_201_CREATED)
def registrar_venta_leche(body: VentaLecheRequest, admin=Depends(require_admin)):
    tanque = fetch_one("SELECT * FROM TANQUE_LECHE WHERE id_tanque = 'tanque-01'")
    disponible = float(tanque["litros_disponibles"]) if tanque else 0.0
    if body.litros_vendidos > disponible + 1e-6:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Stock insuficiente en tanque: intentas vender {body.litros_vendidos} L pero solo hay {disponible:.1f} L aptos.",
        )

    monto_total = round(body.litros_vendidos * body.precio_unitario_litro, 2)
    id_trx = f"trx-{uuid.uuid4()}"
    id_venta = f"vle-{uuid.uuid4()}"
    ts = now_ms()

    conn = get_connection()
    try:
        conn.execute(
            """
            INSERT INTO TRANSACCIONES_FINANCIERAS (
                id_transaccion, id_usuario, tipo_movimiento, categoria,
                monto, fecha_transaccion, descripcion, creado_en
            ) VALUES (?, ?, 'Ingreso', 'Venta de Leche', ?, ?, ?, ?)
            """,
            (
                id_trx,
                admin["id_usuario"],
                monto_total,
                body.fecha_despacho[:10],
                f"Despacho de {body.litros_vendidos} L a {body.comprador_destino}",
                ts,
            ),
        )
        # El trigger trg_cloud_descontar_leche_tanque descuenta litros_disponibles automáticamente
        conn.execute(
            """
            INSERT INTO VENTAS_LECHE (
                id_venta_leche, id_tanque, id_transaccion, fecha_despacho,
                litros_vendidos, precio_unitario_litro, monto_total,
                comprador_destino, id_usuario, creado_en
            ) VALUES (?, 'tanque-01', ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                id_venta,
                id_trx,
                body.fecha_despacho[:10],
                body.litros_vendidos,
                body.precio_unitario_litro,
                monto_total,
                body.comprador_destino.strip(),
                admin["id_usuario"],
                ts,
            ),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Ventas Leche",
            tipo_accion="Despacho Comercial de Tanque",
            entidad_afectada="VENTAS_LECHE",
            id_entidad_afectada=id_venta,
            datos={
                "comprador_destino": body.comprador_destino.strip(),
                "litros_vendidos": body.litros_vendidos,
                "monto_total": monto_total,
            },
        )
    finally:
        conn.close()

    nuevo_tanque = fetch_one("SELECT litros_disponibles FROM TANQUE_LECHE WHERE id_tanque = 'tanque-01'")
    return {
        "id_venta_leche": id_venta,
        "id_transaccion": id_trx,
        "monto_total": monto_total,
        "litros_restantes_tanque": nuevo_tanque["litros_disponibles"] if nuevo_tanque else 0.0,
    }


@router.get("/ventas/canal")
def listar_ventas_canal(admin=Depends(require_admin)):
    rows = fetch_all(
        """
        SELECT vc.*, a.nombre_alias, a.hierro, u.nombre_completo AS nombre_usuario
        FROM VENTAS_CANAL vc
        JOIN ANIMALES a ON a.id_animal = vc.id_animal
        JOIN USUARIOS u ON u.id_usuario = vc.id_usuario
        ORDER BY vc.creado_en DESC
        """
    )
    return {"total": len(rows), "ventas_canal": rows}


@router.post("/ventas/canal", status_code=status.HTTP_201_CREATED)
def registrar_venta_canal(body: VentaCanalRequest, admin=Depends(require_admin)):
    animal = None
    if body.id_animal:
        animal = fetch_one("SELECT * FROM ANIMALES WHERE id_animal = ?", (body.id_animal,))
    elif body.numero_identificador:
        animal = fetch_one(
            "SELECT * FROM ANIMALES WHERE numero_identificador = ? AND estado_actual = 'Activo'",
            (body.numero_identificador.strip().lstrip("#"),),
        )
    if not animal or animal["estado_actual"] != "Activo":
        raise HTTPException(status_code=404, detail="Animal activo no encontrado para venta en canal.")

    # Bloqueo estricto por retiro sanitario de carne
    fecha_ben = body.fecha_beneficio[:10]
    retiro = fetch_one(
        """
        SELECT MAX(es.fecha_fin_retiro_carne) AS max_fin_carne, es.producto_usado
        FROM ANIMAL_EVENTOS_SANITARIOS aes
        JOIN EVENTOS_SANITARIOS es ON es.id_evento_sanitario = aes.id_evento_sanitario
        WHERE aes.id_animal = ? AND aes.retiro_vigente = 1
        """,
        (animal["id_animal"],),
    )
    if retiro and retiro["max_fin_carne"] and retiro["max_fin_carne"] >= fecha_ben:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=(
                f"PROHIBIDO EL BENEFICIO SANITARIO: El animal #{animal['numero_identificador']} "
                f"tiene retiro de carne vigente hasta {retiro['max_fin_carne']} ({retiro['producto_usado']})."
            ),
        )

    peso_canal = round(body.peso_vivo_kg * (body.rendimiento_canal_pct / 100.0), 2)
    monto_total = round(body.peso_vivo_kg * body.precio_kg, 2)
    id_trx = f"trx-{uuid.uuid4()}"
    id_vc = f"vca-{uuid.uuid4()}"
    ts = now_ms()

    conn = get_connection()
    try:
        conn.execute(
            """
            INSERT INTO TRANSACCIONES_FINANCIERAS (
                id_transaccion, id_usuario, tipo_movimiento, categoria,
                monto, fecha_transaccion, descripcion, creado_en
            ) VALUES (?, ?, 'Ingreso', 'Venta de Canal', ?, ?, ?, ?)
            """,
            (
                id_trx,
                admin["id_usuario"],
                monto_total,
                fecha_ben,
                f"Beneficio en canal de #{animal['numero_identificador']} ({animal['nombre_alias']}) -> {body.comprador_matadero}",
                ts,
            ),
        )
        # El trigger trg_cloud_desincorporar_animal_canal cambia estado_actual = 'Desincorporado / Canal'
        # liberando el numero_identificador en uq_numero_id_activo
        conn.execute(
            """
            INSERT INTO VENTAS_CANAL (
                id_venta_canal, id_animal, id_transaccion, id_numero_liberado,
                fecha_beneficio, peso_vivo_kg, rendimiento_canal_pct,
                peso_canal_kg, precio_kg, monto_total, comprador_matadero,
                id_usuario, creado_en
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                id_vc,
                animal["id_animal"],
                id_trx,
                animal["numero_identificador"],
                fecha_ben,
                body.peso_vivo_kg,
                body.rendimiento_canal_pct,
                peso_canal,
                body.precio_kg,
                monto_total,
                body.comprador_matadero.strip(),
                admin["id_usuario"],
                ts,
            ),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Ventas Canal",
            tipo_accion="Liquidación en Canal y Liberación de N° ID",
            entidad_afectada="VENTAS_CANAL",
            id_entidad_afectada=id_vc,
            datos={
                "id_numero_liberado": animal["numero_identificador"],
                "peso_vivo_kg": body.peso_vivo_kg,
                "monto_total": monto_total,
                "comprador_matadero": body.comprador_matadero.strip(),
            },
        )
    finally:
        conn.close()

    return {
        "id_venta_canal": id_vc,
        "id_transaccion": id_trx,
        "id_numero_liberado": animal["numero_identificador"],
        "peso_canal_kg": peso_canal,
        "monto_total": monto_total,
    }


@router.get("/finanzas")
def resumen_y_libro_financiero(admin=Depends(require_admin)):
    movimientos = fetch_all(
        """
        SELECT tf.*, u.nombre_completo AS nombre_usuario
        FROM TRANSACCIONES_FINANCIERAS tf
        JOIN USUARIOS u ON u.id_usuario = tf.id_usuario
        ORDER BY tf.fecha_transaccion DESC, tf.creado_en DESC
        """
    )
    ingresos = round(
        sum(float(m["monto"]) for m in movimientos if m["tipo_movimiento"] == "Ingreso"), 2
    )
    egresos = round(
        sum(float(m["monto"]) for m in movimientos if m["tipo_movimiento"] == "Egreso"), 2
    )
    utilidad = round(ingresos - egresos, 2)

    litros_row = fetch_one("SELECT COALESCE(SUM(cantidad_litros), 0) AS total_litros FROM REGISTROS_ORDENO")
    total_litros = float(litros_row["total_litros"]) if litros_row else 0.0
    costo_por_litro = round(egresos / total_litros, 3) if total_litros > 0 else 0.0

    return {
        "kpis": {
            "total_ingresos": ingresos,
            "total_egresos": egresos,
            "utilidad_neta": utilidad,
            "total_litros_producidos": total_litros,
            "costo_directo_por_litro": costo_por_litro,
        },
        "transacciones": movimientos,
    }


@router.post("/finanzas", status_code=status.HTTP_201_CREATED)
def registrar_transaccion_financiera(
    body: TransaccionFinancieraRequest, admin=Depends(require_admin)
):
    id_trx = f"trx-{uuid.uuid4()}"
    ts = now_ms()
    conn = get_connection()
    try:
        conn.execute(
            """
            INSERT INTO TRANSACCIONES_FINANCIERAS (
                id_transaccion, id_usuario, tipo_movimiento, categoria,
                monto, fecha_transaccion, descripcion, creado_en
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                id_trx,
                admin["id_usuario"],
                body.tipo_movimiento,
                body.categoria.strip(),
                body.monto,
                body.fecha_transaccion[:10],
                body.descripcion.strip(),
                ts,
            ),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Finanzas",
            tipo_accion=f"Asiento de {body.tipo_movimiento}",
            entidad_afectada="TRANSACCIONES_FINANCIERAS",
            id_entidad_afectada=id_trx,
            datos=body.model_dump(),
        )
    finally:
        conn.close()
    return {"id_transaccion": id_trx, "mensaje": "Transacción registrada correctamente."}


@router.get("/admin/resumen-rapido")
def obtener_resumen_ejecutivo_admin(admin=Depends(require_admin)):
    """Alimenta la pantalla principal 'Estado Actual de la Finca' de Inicio (Admin)."""
    hoy_iso = date.today().isoformat()
    tanque = fetch_one("SELECT * FROM TANQUE_LECHE WHERE id_tanque = 'tanque-01'")
    ord_hoy = fetch_one(
        "SELECT COALESCE(SUM(cantidad_litros), 0) AS litros_hoy FROM REGISTROS_ORDENO WHERE substr(fecha_hora, 1, 10) = ? AND es_descarte = 0",
        (hoy_iso,),
    )
    censo = fetch_one(
        """
        SELECT COUNT(*) AS activos,
               COALESCE(SUM(CASE WHEN esta_prenada = 1 THEN 1 ELSE 0 END), 0) AS prenadas
        FROM ANIMALES WHERE estado_actual = 'Activo'
        """
    )
    en_canal = fetch_one("SELECT COUNT(*) AS total_canal FROM VENTAS_CANAL")

    alertas_retiro = fetch_all(
        """
        SELECT DISTINCT a.id_animal, a.numero_identificador, a.nombre_alias,
               es.producto_usado, es.fecha_fin_retiro_leche, es.fecha_fin_retiro_carne
        FROM ANIMAL_EVENTOS_SANITARIOS aes
        JOIN EVENTOS_SANITARIOS es ON es.id_evento_sanitario = aes.id_evento_sanitario
        JOIN ANIMALES a ON a.id_animal = aes.id_animal
        WHERE aes.retiro_vigente = 1
          AND a.estado_actual = 'Activo'
          AND (es.fecha_fin_retiro_leche >= ? OR es.fecha_fin_retiro_carne >= ?)
        """,
        (hoy_iso, hoy_iso),
    )

    alertas_secado = fetch_all(
        """
        SELECT id_animal, numero_identificador, nombre_alias, condicion_fisiologica
        FROM ANIMALES
        WHERE estado_actual = 'Activo' AND condicion_fisiologica = 'Vaca seca'
        """
    )

    finanzas = resumen_y_libro_financiero(admin=admin)["kpis"]

    return {
        "estado_finca": {
            "leche_en_tanque_litros": float(tanque["litros_disponibles"]) if tanque else 0.0,
            "capacidad_tanque_litros": float(tanque["capacidad_maxima_litros"]) if tanque else 2000.0,
            "ordenado_hoy_litros": float(ord_hoy["litros_hoy"]) if ord_hoy else 0.0,
            "rebano_activo_total": int(censo["activos"]) if censo else 0,
            "hembras_prenadas": int(censo["prenadas"]) if censo else 0,
            "beneficiados_en_canal": int(en_canal["total_canal"]) if en_canal else 0,
            "animales_en_retiro_sanitario": len(alertas_retiro),
            "utilidad_en_caja_usd": finanzas["utilidad_neta"],
            "costo_directo_litro_usd": finanzas["costo_directo_por_litro"],
        },
        "alertas_prioritarias": {
            "retiros_sanitarios": alertas_retiro,
            "vacas_secas_gestacion": alertas_secado,
        },
    }


@router.get("/admin/historial")
def consultar_bitacora_auditoria(
    rol: Optional[str] = None,
    modulo: Optional[str] = None,
    origen: Optional[str] = None,
    q: Optional[str] = None,
    limit: int = 100,
    admin=Depends(require_admin),
):
    sql = """
        SELECT h.*, u.nombre_completo AS nombre_usuario, u.identificador_acceso
        FROM HISTORIAL_ACCIONES h
        JOIN USUARIOS u ON u.id_usuario = h.id_usuario
        WHERE 1 = 1
    """
    params = []
    if rol and rol.upper() != "TODOS":
        sql += " AND h.rol_momento = ?"
        params.append(rol)
    if modulo and modulo.upper() != "TODOS":
        sql += " AND h.modulo = ?"
        params.append(modulo)
    if origen and origen.upper() != "TODOS":
        sql += " AND h.origen_conectividad = ?"
        params.append(origen)
    if q:
        like = f"%{q.strip()}%"
        sql += " AND (u.nombre_completo LIKE ? OR h.tipo_accion LIKE ? OR h.datos_json LIKE ?)"
        params.extend([like, like, like])

    sql += " ORDER BY h.fecha_hora_servidor DESC LIMIT ?"
    params.append(limit)

    rows = fetch_all(sql, tuple(params))
    for r in rows:
        try:
            r["datos"] = json.loads(r["datos_json"])
        except Exception:
            r["datos"] = {}
    return {"total": len(rows), "historial": rows}
