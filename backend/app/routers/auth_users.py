import uuid
from fastapi import APIRouter, Depends, HTTPException, status

from ..database import fetch_all, fetch_one, get_connection, now_ms, registrar_auditoria
from ..schemas import (
    ActualizarUsuarioRequest,
    BootstrapInicialRequest,
    CrearUsuarioRequest,
    EstadoUsuarioRequest,
    LoginRequest,
)
from ..security import (
    create_access_token,
    get_current_user,
    hash_credential,
    require_admin,
    verify_credential,
)

router = APIRouter(prefix="/api/v1", tags=["Autenticación y Usuarios (RBAC)"])


@router.post("/auth/bootstrap-inicial")
def bootstrap_configuracion_inicial(body: BootstrapInicialRequest):
    """
    Registra o sincroniza la Configuración Inicial de primera vez (Cuenta Principal
    del Propietario/Administrador + Datos Básicos de la Finca), ya sea en línea
    durante el onboarding o de forma diferida cuando el teléfono recupera internet.
    """
    login_clean = body.identificador_acceso.strip().lower().replace(" ", "")
    if not login_clean:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Debes indicar un identificador de usuario válido.",
        )

    ts = now_ms()
    cargo = body.cargo_finca.strip() or "Propietario / Administrador General"
    cred_hash = hash_credential(body.credencial.strip())
    origen = (
        "OFFLINE_SINCRONIZADO"
        if body.origen_conectividad == "OFFLINE_SINCRONIZADO"
        else "ONLINE_DIRECTO"
    )

    existente = fetch_one(
        """
        SELECT id_usuario FROM USUARIOS
        WHERE LOWER(identificador_acceso) = ? OR (id_usuario = ? AND ? IS NOT NULL)
        """,
        (login_clean, body.id_usuario, body.id_usuario),
    )
    user_id = existente["id_usuario"] if existente else (body.id_usuario or f"usr-{uuid.uuid4()}")
    cfg = body.configuracion

    conn = get_connection()
    try:
        if existente:
            conn.execute(
                """
                UPDATE USUARIOS
                SET nombre_completo = ?, cedula_telefono = ?, cargo_finca = ?,
                    identificador_acceso = ?, credencial_hash = ?,
                    rol = 'ADMINISTRADOR', activo = 1, ultimo_acceso_en = ?
                WHERE id_usuario = ?
                """,
                (
                    body.nombre_completo.strip(),
                    body.cedula_telefono.strip() if body.cedula_telefono else None,
                    cargo,
                    login_clean,
                    cred_hash,
                    ts,
                    user_id,
                ),
            )
        else:
            conn.execute(
                """
                INSERT INTO USUARIOS (
                    id_usuario, nombre_completo, cedula_telefono, cargo_finca,
                    identificador_acceso, credencial_hash, rol, activo,
                    creado_por_usuario, ultimo_acceso_en, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, 'ADMINISTRADOR', 1, NULL, ?, ?)
                """,
                (
                    user_id,
                    body.nombre_completo.strip(),
                    body.cedula_telefono.strip() if body.cedula_telefono else None,
                    cargo,
                    login_clean,
                    cred_hash,
                    ts,
                    ts,
                ),
            )

        cfg_actual = fetch_one("SELECT id_config FROM CONFIGURACION_FINCA WHERE id_config = 1")
        if cfg_actual:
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
                    cfg.nombre_finca.strip(),
                    cfg.hierro_oficial.strip(),
                    cfg.proposito_principal,
                    cfg.ubicacion.strip() if cfg.ubicacion else None,
                    cfg.capacidad_tanque_litros,
                    cfg.precio_ref_leche,
                    cfg.precio_ref_carne_kg,
                    cfg.dias_gestacion_ref,
                    cfg.dias_alerta_secado,
                    ts,
                ),
            )
        else:
            conn.execute(
                """
                INSERT INTO CONFIGURACION_FINCA (
                    id_config, nombre_finca, hierro_oficial, proposito_principal,
                    ubicacion, capacidad_tanque_litros, precio_ref_leche,
                    precio_ref_carne_kg, dias_gestacion_ref, dias_alerta_secado, actualizado_en
                ) VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    cfg.nombre_finca.strip(),
                    cfg.hierro_oficial.strip(),
                    cfg.proposito_principal,
                    cfg.ubicacion.strip() if cfg.ubicacion else None,
                    cfg.capacidad_tanque_litros,
                    cfg.precio_ref_leche,
                    cfg.precio_ref_carne_kg,
                    cfg.dias_gestacion_ref,
                    cfg.dias_alerta_secado,
                    ts,
                ),
            )

        tanque_actual = fetch_one("SELECT id_tanque FROM TANQUE_LECHE WHERE id_tanque = 'tanque-01'")
        if tanque_actual:
            conn.execute(
                "UPDATE TANQUE_LECHE SET capacidad_maxima_litros = ?, ultima_actualizacion = ? WHERE id_tanque = 'tanque-01'",
                (cfg.capacidad_tanque_litros, ts),
            )
        else:
            conn.execute(
                """
                INSERT INTO TANQUE_LECHE (id_tanque, capacidad_maxima_litros, litros_disponibles, ultima_actualizacion)
                VALUES ('tanque-01', ?, 0.0, ?)
                """,
                (cfg.capacidad_tanque_litros, ts),
            )

        registrar_auditoria(
            conn,
            id_usuario=user_id,
            rol_momento="ADMINISTRADOR",
            modulo="Configuración Inicial",
            tipo_accion="Registro Inicial de Propietario y Finca",
            entidad_afectada="CONFIGURACION_FINCA",
            id_entidad_afectada="1",
            datos={
                "identificador_acceso": login_clean,
                "nombre_finca": cfg.nombre_finca.strip(),
                "hierro_oficial": cfg.hierro_oficial.strip(),
                "proposito_principal": cfg.proposito_principal,
            },
            origen_conectividad=origen,
            fecha_hora_campo=body.fecha_hora_campo,
        )
    finally:
        conn.close()

    user_dict = {
        "id_usuario": user_id,
        "nombre_completo": body.nombre_completo.strip(),
        "cedula_telefono": body.cedula_telefono.strip() if body.cedula_telefono else None,
        "cargo_finca": cargo,
        "identificador_acceso": login_clean,
        "rol": "ADMINISTRADOR",
        "activo": True,
    }
    token = create_access_token(user_dict)
    return {
        "mensaje": "Configuración inicial guardada en SQLite Cloud.",
        "token": token,
        "usuario": user_dict,
        "configuracion": cfg.model_dump(),
    }


@router.post("/auth/login")
def iniciar_sesion(body: LoginRequest):
    login_clean = body.identificador_acceso.strip().lower()
    user = fetch_one(
        """
        SELECT id_usuario, nombre_completo, cedula_telefono, cargo_finca,
               identificador_acceso, credencial_hash, rol, activo
        FROM USUARIOS
        WHERE LOWER(identificador_acceso) = ?
        """,
        (login_clean,),
    )
    if not user or not verify_credential(body.credencial, user["credencial_hash"]):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Usuario o PIN/contraseña incorrectos.",
        )
    if int(user["activo"]) != 1:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Acceso denegado: tu cuenta fue suspendida por el Administrador.",
        )

    ts = now_ms()
    conn = get_connection()
    try:
        conn.execute(
            "UPDATE USUARIOS SET ultimo_acceso_en = ? WHERE id_usuario = ?",
            (ts, user["id_usuario"]),
        )
        registrar_auditoria(
            conn,
            id_usuario=user["id_usuario"],
            rol_momento=user["rol"],
            modulo="Autenticación",
            tipo_accion="Inicio de Sesión",
            entidad_afectada="USUARIOS",
            id_entidad_afectada=user["id_usuario"],
            datos={"identificador_acceso": user["identificador_acceso"], "cargo": user["cargo_finca"]},
        )
    finally:
        conn.close()

    token = create_access_token(user)
    return {
        "token": token,
        "usuario": {
            "id_usuario": user["id_usuario"],
            "nombre_completo": user["nombre_completo"],
            "cedula_telefono": user["cedula_telefono"],
            "cargo_finca": user["cargo_finca"],
            "identificador_acceso": user["identificador_acceso"],
            "rol": user["rol"],
            "activo": bool(user["activo"]),
        },
    }


@router.get("/auth/me")
def perfil_actual(current_user=Depends(get_current_user)):
    return {
        "usuario": {
            **current_user,
            "activo": bool(current_user["activo"]),
        }
    }


@router.get("/usuarios")
def listar_usuarios(admin=Depends(require_admin)):
    rows = fetch_all(
        """
        SELECT id_usuario, nombre_completo, cedula_telefono, cargo_finca,
               identificador_acceso, rol, activo, creado_por_usuario,
               ultimo_acceso_en, creado_en
        FROM USUARIOS
        ORDER BY creado_en ASC
        """
    )
    for r in rows:
        r["activo"] = bool(r["activo"])
    return {"total": len(rows), "usuarios": rows}


@router.post("/usuarios", status_code=status.HTTP_201_CREATED)
def crear_usuario(body: CrearUsuarioRequest, admin=Depends(require_admin)):
    login_clean = body.identificador_acceso.strip().lower().replace(" ", "")
    existente = fetch_one(
        "SELECT id_usuario FROM USUARIOS WHERE LOWER(identificador_acceso) = ?",
        (login_clean,),
    )
    if existente:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"El identificador de acceso '@{login_clean}' ya está registrado.",
        )

    nuevo_id = (body.id_usuario or "").strip() or f"usr-{uuid.uuid4()}"
    ts = now_ms()
    cargo = body.cargo_finca.strip() or "Trabajador de Finca"

    conn = get_connection()
    try:
        conn.execute(
            """
            INSERT INTO USUARIOS (
                id_usuario, nombre_completo, cedula_telefono, cargo_finca,
                identificador_acceso, credencial_hash, rol, activo,
                creado_por_usuario, creado_en
            ) VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?, ?)
            """,
            (
                nuevo_id,
                body.nombre_completo.strip(),
                body.cedula_telefono.strip() if body.cedula_telefono else None,
                cargo,
                login_clean,
                hash_credential(body.credencial.strip()),
                body.rol,
                admin["id_usuario"],
                ts,
            ),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Usuarios",
            tipo_accion="Alta de Usuario / Trabajador",
            entidad_afectada="USUARIOS",
            id_entidad_afectada=nuevo_id,
            datos={
                "nombre_completo": body.nombre_completo.strip(),
                "identificador_acceso": login_clean,
                "cargo_finca": cargo,
                "rol": body.rol,
            },
        )
    finally:
        conn.close()

    return {
        "mensaje": "Usuario creado correctamente.",
        "id_usuario": nuevo_id,
        "identificador_acceso": login_clean,
        "cargo_finca": cargo,
        "rol": body.rol,
    }


@router.put("/usuarios/{id_usuario}")
def actualizar_usuario(
    id_usuario: str, body: ActualizarUsuarioRequest, admin=Depends(require_admin)
):
    actual = fetch_one("SELECT * FROM USUARIOS WHERE id_usuario = ?", (id_usuario,))
    if not actual:
        raise HTTPException(status_code=404, detail="Usuario no encontrado.")

    nombre = body.nombre_completo.strip() if body.nombre_completo else actual["nombre_completo"]
    cedula = body.cedula_telefono.strip() if body.cedula_telefono is not None else actual["cedula_telefono"]
    cargo = body.cargo_finca.strip() if body.cargo_finca else actual["cargo_finca"]
    rol = body.rol if body.rol else actual["rol"]
    cred_hash = (
        hash_credential(body.nueva_credencial.strip())
        if body.nueva_credencial
        else actual["credencial_hash"]
    )

    conn = get_connection()
    try:
        conn.execute(
            """
            UPDATE USUARIOS
            SET nombre_completo = ?, cedula_telefono = ?, cargo_finca = ?,
                rol = ?, credencial_hash = ?
            WHERE id_usuario = ?
            """,
            (nombre, cedula, cargo, rol, cred_hash, id_usuario),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Usuarios",
            tipo_accion="Actualización de Perfil / Credencial",
            entidad_afectada="USUARIOS",
            id_entidad_afectada=id_usuario,
            datos={
                "nombre_completo": nombre,
                "cargo_finca": cargo,
                "rol": rol,
                "credencial_actualizada": bool(body.nueva_credencial),
            },
        )
    finally:
        conn.close()

    return {"mensaje": "Usuario actualizado correctamente.", "id_usuario": id_usuario}


@router.patch("/usuarios/{id_usuario}/estado")
def cambiar_estado_usuario(
    id_usuario: str, body: EstadoUsuarioRequest, admin=Depends(require_admin)
):
    if id_usuario == admin["id_usuario"] and not body.activo:
        raise HTTPException(
            status_code=400,
            detail="No puedes suspender tu propia cuenta activa de Administrador.",
        )
    actual = fetch_one("SELECT nombre_completo, identificador_acceso FROM USUARIOS WHERE id_usuario = ?", (id_usuario,))
    if not actual:
        raise HTTPException(status_code=404, detail="Usuario no encontrado.")

    nuevo_estado = 1 if body.activo else 0
    conn = get_connection()
    try:
        conn.execute(
            "UPDATE USUARIOS SET activo = ? WHERE id_usuario = ?",
            (nuevo_estado, id_usuario),
        )
        registrar_auditoria(
            conn,
            id_usuario=admin["id_usuario"],
            rol_momento=admin["rol"],
            modulo="Usuarios",
            tipo_accion="Reactivación de Usuario" if body.activo else "Suspensión Lógica de Usuario",
            entidad_afectada="USUARIOS",
            id_entidad_afectada=id_usuario,
            datos={"usuario": actual["identificador_acceso"], "activo": body.activo},
        )
    finally:
        conn.close()

    return {
        "mensaje": "Estado de acceso actualizado (sin borrado físico; historial preservado).",
        "id_usuario": id_usuario,
        "activo": body.activo,
    }
