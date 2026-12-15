import os
import threading
import time
import uuid
from typing import Any, Dict, Optional

import bcrypt
import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .database import fetch_one

_USER_CACHE_TTL_SECONDS = float(os.getenv("USER_CACHE_TTL_SECONDS", "20"))
_USER_CACHE: Dict[str, tuple[float, Dict[str, Any]]] = {}
_USER_CACHE_LOCK = threading.Lock()


def invalidate_user_cache(id_usuario: Optional[str] = None) -> None:
    """Invalida caché de sesión inmediatamente al suspender o editar un usuario (MEJ-08)."""
    with _USER_CACHE_LOCK:
        if id_usuario:
            _USER_CACHE.pop(id_usuario, None)
        else:
            _USER_CACHE.clear()

APP_ENV = os.getenv("APP_ENV", "development").strip().lower()
_RAW_JWT_SECRET = os.getenv("JWT_SECRET", "").strip()

if APP_ENV == "production":
    if not _RAW_JWT_SECRET or len(_RAW_JWT_SECRET) < 32:
        raise RuntimeError(
            "Seguridad (MEJ-03): En APP_ENV=production debes definir JWT_SECRET con al menos 32 caracteres."
        )
    JWT_SECRET = _RAW_JWT_SECRET
else:
    JWT_SECRET = _RAW_JWT_SECRET or "fincacontrol_dev_secret_2026_local_only"

JWT_ALGORITHM = "HS256"
JWT_EXPIRE_HOURS = int(os.getenv("JWT_EXPIRE_HOURS", "72"))
JWT_REFRESH_EXPIRE_DAYS = int(os.getenv("JWT_REFRESH_EXPIRE_DAYS", "30"))

bearer_scheme = HTTPBearer(auto_error=False)


def hash_credential(plain_text: str) -> str:
    salt = bcrypt.gensalt(rounds=10)
    return bcrypt.hashpw(plain_text.encode("utf-8"), salt).decode("utf-8")


def verify_credential(plain_text: str, hashed: str) -> bool:
    try:
        return bcrypt.checkpw(plain_text.encode("utf-8"), hashed.encode("utf-8"))
    except Exception:
        return False


def create_access_token(user: Dict[str, Any]) -> str:
    now = int(time.time())
    payload = {
        "sub": user["id_usuario"],
        "finca": user.get("id_finca", "finca-01"),
        "login": user["identificador_acceso"],
        "rol": user["rol"],
        "nombre": user["nombre_completo"],
        "typ": "access",
        "iat": now,
        "exp": now + (JWT_EXPIRE_HOURS * 3600),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)


def create_refresh_token(user: Dict[str, Any]) -> str:
    now = int(time.time())
    payload = {
        "sub": user["id_usuario"],
        "finca": user.get("id_finca", "finca-01"),
        "login": user["identificador_acceso"],
        "rol": user["rol"],
        "typ": "refresh",
        "jti": str(uuid.uuid4()),
        "iat": now,
        "exp": now + (JWT_REFRESH_EXPIRE_DAYS * 86400),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)


def decode_refresh_token(token: str) -> Dict[str, Any]:
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGORITHM])
    except jwt.ExpiredSignatureError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="El refresh token expiró. Inicia sesión nuevamente.",
        )
    except jwt.InvalidTokenError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Refresh token inválido.",
        )
    if payload.get("typ") != "refresh":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="El token proporcionado no es un refresh token válido.",
        )
    return payload


def get_current_user(
    creds: HTTPAuthorizationCredentials = Depends(bearer_scheme),
) -> Dict[str, Any]:
    if not creds or not creds.credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token de autenticación requerido.",
        )
    try:
        payload = jwt.decode(creds.credentials, JWT_SECRET, algorithms=[JWT_ALGORITHM])
    except jwt.ExpiredSignatureError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="La sesión ha expirado. Inicia sesión nuevamente.",
        )
    except jwt.InvalidTokenError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token de sesión inválido.",
        )

    if payload.get("typ") == "refresh":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="No se puede usar un refresh token como token de acceso.",
        )

    uid = payload["sub"]
    now_mono = time.monotonic()
    user = None
    if _USER_CACHE_TTL_SECONDS > 0:
        with _USER_CACHE_LOCK:
            cached = _USER_CACHE.get(uid)
            if cached and cached[0] > now_mono:
                user = cached[1]

    if user is None:
        user = fetch_one(
            "SELECT id_usuario, id_finca, nombre_completo, cedula_telefono, cargo_finca, identificador_acceso, rol, activo FROM USUARIOS WHERE id_usuario = ?",
            (uid,),
        )
        if user and _USER_CACHE_TTL_SECONDS > 0:
            with _USER_CACHE_LOCK:
                _USER_CACHE[uid] = (now_mono + _USER_CACHE_TTL_SECONDS, user)

    if not user:
        raise HTTPException(status_code=401, detail="Usuario no encontrado.")
    if int(user["activo"]) != 1:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cuenta suspendida por el Administrador.",
        )
    return user


def require_admin(user: Dict[str, Any] = Depends(get_current_user)) -> Dict[str, Any]:
    if user["rol"] != "ADMINISTRADOR":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Operación exclusiva para el rol ADMINISTRADOR.",
        )
    return user
