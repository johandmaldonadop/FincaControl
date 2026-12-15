import uuid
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
    ActualizarUsuarioRequest,
    BootstrapInicialRequest,
    CrearUsuarioRequest,
    EstadoUsuarioRequest,
    LoginRequest,
    RefreshTokenRequest,
)
from ..security import (
    create_access_token,
    create_refresh_token,
    decode_refresh_token,
    get_current_user,
    hash_credential,
    invalidate_user_cache,
    require_admin,
    verify_credential,
)

router = APIRouter(prefix="/api/v1", tags=["Autenticación, Multi-Finca y Usuarios (RBAC)"])


def _tanque_id_for_finca(id_finca: str) -> str:
    return "tanque-01" if id_finca == "finca-01" else f"tanque-{id_finca}"


@router.get("/auth/disponible")
def verificar_disponibilidad_usuario(login: str = Query(..., min_length=1)):
    """
    Verifica en tiempo real si un identificador_acceso está libre globalmente
    (ningún dueño ni trabajador de ninguna finca puede repetir nombre de usuario).
    """
    login_clean = login.strip().lower().replace(" ", "")
    if len(login_clean) < 3:
        return {
            "disponible": False,
            "login": login_clean,
            "mensaje": "El nombre de usuario debe tener al menos 3 caracteres.",
        }
    existente = fetch_one(
        "SELECT id_usuario FROM USUARIOS WHERE LOWER(identificador_acceso) = ?",
        (login_clean,),
    )
    if existente:
        return {
            "disponible": False,
            "login": login_clean,
            "mensaje": f"El usuario '@{login_clean}' ya pertenece a otra cuenta. Elige otro o inicia sesión.",
        }
    return {
        "disponible": True,
        "login": login_clean,
        "mensaje": f"El usuario '@{login_clean}' está disponible.",
    }


@router.post("/auth/bootstrap-inicial")
def bootstrap_configuracion_inicial(body: BootstrapInicialRequest):
    """
    Crea una NUEVA Finca completamente aislada (id_finca único) y su Cuenta Principal
    de Propietario/Administrador.
    REGLA INVIOLABLE: Jamás sobrescribe un usuario ni una finca existente. Si el
    identificador_acceso ya existe (en cualquier finca o rol), rechaza con 409 Conflict.
    """
    login_clean = body.identificador_acceso.strip().lower().replace(" ", "")
    if len(login_clean) < 3:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El nombre de usuario debe tener al menos 3 caracteres.",
        )

    ts = now_ms()
    cargo = body.cargo_finca.strip() or "Propietario / Administrador General"
    cred_hash = hash_credential(body.credencial.strip())
    origen = (
        "OFFLINE_SINCRONIZADO"
        if body.origen_conectividad == "OFFLINE_SINCRONIZADO"
        else "ONLINE_DIRECTO"
    )
    cfg = body.configuracion

    id_finca = f"fin-{uuid.uuid4().hex[:12]}"
    id_tanque = _tanque_id_for_finca(id_finca)
    candidato_uid = (body.id_usuario or "").strip()
    user_id = candidato_uid or f"usr-{uuid.uuid4()}"

    try:
        with transaction() as conn:
            existente = conn.fetch_one(
                "SELECT id_usuario FROM USUARIOS WHERE LOWER(identificador_acceso) = ?",
                (login_clean,),
            )
            if existente:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"El nombre de usuario '@{login_clean}' ya pertenece a otra cuenta. Elige otro nombre de usuario o inicia sesión.",
                )

            if candidato_uid and conn.fetch_one(
                "SELECT id_usuario FROM USUARIOS WHERE id_usuario = ?", (candidato_uid,)
            ):
                user_id = f"usr-{uuid.uuid4()}"

            conn.execute(
                """
                INSERT INTO CONFIGURACION_FINCA (
                    id_finca, nombre_finca, hierro_oficial, proposito_principal,
                    ubicacion, capacidad_tanque_litros, precio_ref_leche,
                    precio_ref_carne_kg, dias_gestacion_ref, dias_alerta_secado, actualizado_en
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    id_finca,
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

            conn.execute(
                """
                INSERT INTO TANQUE_LECHE (
                    id_tanque, id_finca, capacidad_maxima_litros, litros_disponibles, ultima_actualizacion
                ) VALUES (?, ?, ?, 0.0, ?)
                """,
                (id_tanque, id_finca, cfg.capacidad_tanque_litros, ts),
            )

            conn.execute(
                """
                INSERT INTO USUARIOS (
                    id_usuario, id_finca, nombre_completo, cedula_telefono, cargo_finca,
                    identificador_acceso, credencial_hash, rol, activo,
                    creado_por_usuario, ultimo_acceso_en, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, ?, 'ADMINISTRADOR', 1, NULL, ?, ?)
                """,
                (
                    user_id,
                    id_finca,
                    body.nombre_completo.strip(),
                    body.cedula_telefono.strip() if body.cedula_telefono else None,
                    cargo,
                    login_clean,
                    cred_hash,
                    ts,
                    ts,
                ),
            )

            registrar_auditoria(
                conn,
                id_usuario=user_id,
                rol_momento="ADMINISTRADOR",
                modulo="Configuración Inicial",
                tipo_accion="Creación de Nueva Finca y Cuenta Principal",
                entidad_afectada="CONFIGURACION_FINCA",
                id_entidad_afectada=id_finca,
                datos={
                    "id_finca": id_finca,
                    "identificador_acceso": login_clean,
                    "nombre_finca": cfg.nombre_finca.strip(),
                    "hierro_oficial": cfg.hierro_oficial.strip(),
                    "proposito_principal": cfg.proposito_principal,
                },
                id_finca=id_finca,
                origen_conectividad=origen,
                fecha_hora_campo=body.fecha_hora_campo,
            )
    except HTTPException:
        raise
    except Exception as exc:
        if is_unique_violation(exc):
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"El nombre de usuario '@{login_clean}' ya pertenece a otra cuenta.",
            )
        raise

    user_dict = {
        "id_usuario": user_id,
        "id_finca": id_finca,
        "nombre_completo": body.nombre_completo.strip(),
        "cedula_telefono": body.cedula_telefono.strip() if body.cedula_telefono else None,
        "cargo_finca": cargo,
        "identificador_acceso": login_clean,
        "rol": "ADMINISTRADOR",
        "activo": True,
    }
    token = create_access_token(user_dict)
    refresh_token = create_refresh_token(user_dict)
    return {
        "mensaje": "Finca y cuenta registradas correctamente en SQLite Cloud.",
        "token": token,
        "refresh_token": refresh_token,
        "usuario": user_dict,
        "configuracion": cfg.model_dump(),
    }


@router.post("/auth/login")
def iniciar_sesion(body: LoginRequest):
    login_clean = body.identificador_acceso.strip().lower()
    user = fetch_one(
        """
        SELECT id_usuario, id_finca, nombre_completo, cedula_telefono, cargo_finca,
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

    id_finca = user.get("id_finca") or "finca-01"
    ts = now_ms()
    with transaction() as conn:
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
            id_finca=id_finca,
        )

    token = create_access_token(user)
    refresh_token = create_refresh_token(user)
    return {
        "token": token,
        "refresh_token": refresh_token,
        "usuario": {
            "id_usuario": user["id_usuario"],
            "id_finca": id_finca,
            "nombre_completo": user["nombre_completo"],
            "cedula_telefono": user["cedula_telefono"],
            "cargo_finca": user["cargo_finca"],
            "identificador_acceso": user["identificador_acceso"],
            "rol": user["rol"],
            "activo": bool(user["activo"]),
        },
    }


@router.post("/auth/refresh")
def renovar_token_sesion(body: RefreshTokenRequest):
    """Renueva el JWT de acceso y rota el refresh token sin requerir contraseña en texto plano."""
    payload = decode_refresh_token(body.refresh_token)
    user = fetch_one(
        """
        SELECT id_usuario, id_finca, nombre_completo, cedula_telefono, cargo_finca,
               identificador_acceso, rol, activo
        FROM USUARIOS
        WHERE id_usuario = ?
        """,
        (payload["sub"],),
    )
    if not user:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Usuario no encontrado.")
    if int(user["activo"]) != 1:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cuenta suspendida por el Administrador.",
        )

    new_access = create_access_token(user)
    new_refresh = create_refresh_token(user)
    return {
        "token": new_access,
        "refresh_token": new_refresh,
        "usuario": {
            "id_usuario": user["id_usuario"],
            "id_finca": user.get("id_finca") or "finca-01",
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
    id_finca = admin.get("id_finca") or "finca-01"
    rows = fetch_all(
        """
        SELECT id_usuario, id_finca, nombre_completo, cedula_telefono, cargo_finca,
               identificador_acceso, rol, activo, creado_por_usuario,
               ultimo_acceso_en, creado_en
        FROM USUARIOS
        WHERE id_finca = ?
        ORDER BY creado_en ASC
        """,
        (id_finca,),
    )
    for r in rows:
        r["activo"] = bool(r["activo"])
    return {"total": len(rows), "usuarios": rows}


@router.post("/usuarios", status_code=status.HTTP_201_CREATED)
def crear_usuario(body: CrearUsuarioRequest, admin=Depends(require_admin)):
    id_finca = admin.get("id_finca") or "finca-01"
    login_clean = body.identificador_acceso.strip().lower().replace(" ", "")
    if len(login_clean) < 3:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El identificador de acceso debe tener al menos 3 caracteres.",
        )
    candidato_uid = (body.id_usuario or "").strip()
    nuevo_id = candidato_uid or f"usr-{uuid.uuid4()}"
    ts = now_ms()
    cargo = body.cargo_finca.strip() or "Trabajador de Finca"
    cred_hash = hash_credential(body.credencial.strip())

    try:
        with transaction() as conn:
            # Unicidad global: ningún trabajador ni dueño de ninguna finca puede repetir login
            existente = conn.fetch_one(
                "SELECT id_usuario FROM USUARIOS WHERE LOWER(identificador_acceso) = ?",
                (login_clean,),
            )
            if existente:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"El identificador de acceso '@{login_clean}' ya está ocupado. Elige uno distinto.",
                )

            if candidato_uid and conn.fetch_one(
                "SELECT id_usuario FROM USUARIOS WHERE id_usuario = ?", (candidato_uid,)
            ):
                nuevo_id = f"usr-{uuid.uuid4()}"

            conn.execute(
                """
                INSERT INTO USUARIOS (
                    id_usuario, id_finca, nombre_completo, cedula_telefono, cargo_finca,
                    identificador_acceso, credencial_hash, rol, activo,
                    creado_por_usuario, creado_en
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?)
                """,
                (
                    nuevo_id,
                    id_finca,
                    body.nombre_completo.strip(),
                    body.cedula_telefono.strip() if body.cedula_telefono else None,
                    cargo,
                    login_clean,
                    cred_hash,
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
                id_finca=id_finca,
            )
    except HTTPException:
        raise
    except Exception as exc:
        if is_unique_violation(exc):
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"El identificador de acceso '@{login_clean}' ya está ocupado.",
            )
        raise

    return {
        "mensaje": "Usuario creado correctamente.",
        "id_usuario": nuevo_id,
        "id_finca": id_finca,
        "identificador_acceso": login_clean,
        "cargo_finca": cargo,
        "rol": body.rol,
    }


@router.put("/usuarios/{id_usuario}")
def actualizar_usuario(
    id_usuario: str, body: ActualizarUsuarioRequest, admin=Depends(require_admin)
):
    id_finca = admin.get("id_finca") or "finca-01"
    with transaction() as conn:
        actual = conn.fetch_one(
            "SELECT * FROM USUARIOS WHERE id_usuario = ? AND id_finca = ?",
            (id_usuario, id_finca),
        )
        if not actual:
            raise HTTPException(status_code=404, detail="Usuario no encontrado en tu finca.")

        nombre = body.nombre_completo.strip() if body.nombre_completo else actual["nombre_completo"]
        cedula = body.cedula_telefono.strip() if body.cedula_telefono is not None else actual["cedula_telefono"]
        cargo = body.cargo_finca.strip() if body.cargo_finca else actual["cargo_finca"]
        rol = body.rol if body.rol else actual["rol"]
        cred_hash = (
            hash_credential(body.nueva_credencial.strip())
            if body.nueva_credencial
            else actual["credencial_hash"]
        )

        conn.execute(
            """
            UPDATE USUARIOS
            SET nombre_completo = ?, cedula_telefono = ?, cargo_finca = ?,
                rol = ?, credencial_hash = ?
            WHERE id_usuario = ? AND id_finca = ?
            """,
            (nombre, cedula, cargo, rol, cred_hash, id_usuario, id_finca),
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
            id_finca=id_finca,
        )

    invalidate_user_cache(id_usuario)
    return {"mensaje": "Usuario actualizado correctamente.", "id_usuario": id_usuario}


@router.patch("/usuarios/{id_usuario}/estado")
def cambiar_estado_usuario(
    id_usuario: str, body: EstadoUsuarioRequest, admin=Depends(require_admin)
):
    id_finca = admin.get("id_finca") or "finca-01"
    if id_usuario == admin["id_usuario"] and not body.activo:
        raise HTTPException(
            status_code=400,
            detail="No puedes suspender tu propia cuenta activa de Administrador.",
        )

    nuevo_estado = 1 if body.activo else 0
    with transaction() as conn:
        actual = conn.fetch_one(
            "SELECT nombre_completo, identificador_acceso FROM USUARIOS WHERE id_usuario = ? AND id_finca = ?",
            (id_usuario, id_finca),
        )
        if not actual:
            raise HTTPException(status_code=404, detail="Usuario no encontrado en tu finca.")

        conn.execute(
            "UPDATE USUARIOS SET activo = ? WHERE id_usuario = ? AND id_finca = ?",
            (nuevo_estado, id_usuario, id_finca),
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
            id_finca=id_finca,
        )

    invalidate_user_cache(id_usuario)
    return {
        "mensaje": "Estado de acceso actualizado (sin borrado físico; historial preservado).",
        "id_usuario": id_usuario,
        "activo": body.activo,
    }
