import os
import time
from typing import Any, Dict

import bcrypt
import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .database import fetch_one

JWT_SECRET = os.getenv("JWT_SECRET", "fincacontrol_dev_secret_2026")
JWT_ALGORITHM = "HS256"
JWT_EXPIRE_HOURS = int(os.getenv("JWT_EXPIRE_HOURS", "72"))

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
        "login": user["identificador_acceso"],
        "rol": user["rol"],
        "nombre": user["nombre_completo"],
        "iat": now,
        "exp": now + (JWT_EXPIRE_HOURS * 3600),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)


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

    user = fetch_one(
        "SELECT id_usuario, nombre_completo, cedula_telefono, cargo_finca, identificador_acceso, rol, activo FROM USUARIOS WHERE id_usuario = ?",
        (payload["sub"],),
    )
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
