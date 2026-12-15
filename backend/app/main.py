import logging
import os
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from .database import (
    DatabaseUnavailableError,
    close_pool,
    ensure_multifinca_schema,
    fetch_one,
    get_active_db_name,
    init_pool,
    is_unique_violation,
)
from .routers import auth_users, campo_ops, comercial_admin, core_finca

logging.basicConfig(
    level=os.getenv("LOG_LEVEL", "INFO").upper(),
    format="%(asctime)s | %(levelname)s | %(name)s | %(message)s",
)
logger = logging.getLogger("fincacontrol.api")


@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info("Iniciando FincaControl API Multi-Finca (BD: %s)...", get_active_db_name())
    init_pool(prewarm=1)
    ensure_multifinca_schema()
    try:
        yield
    finally:
        logger.info("Apagando FincaControl API y cerrando pool de conexiones...")
        close_pool()


app = FastAPI(
    title="FincaControl API Central (SQLite Cloud)",
    description=(
        "API REST /api/v1 para FincaControl (Ganadería Doble Propósito). "
        "Conectada a SQLite Cloud como Fuente Única de Verdad con soporte RBAC (Propuesta A) "
        "y sincronización idempotente de Cola Offline de Campo."
    ),
    version="1.1.0",
    lifespan=lifespan,
)

_raw_cors = os.getenv("CORS_ALLOWED_ORIGINS", "*").strip()
if _raw_cors == "*" or not _raw_cors:
    _cors_origins = ["*"]
    _cors_credentials = False
else:
    _cors_origins = [o.strip() for o in _raw_cors.split(",") if o.strip()]
    _cors_credentials = True

app.add_middleware(
    CORSMiddleware,
    allow_origins=_cors_origins,
    allow_credentials=_cors_credentials,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(DatabaseUnavailableError)
async def handle_db_unavailable(request: Request, exc: DatabaseUnavailableError):
    logger.error("BD no disponible en %s: %s", request.url.path, exc)
    return JSONResponse(
        status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        content={"detail": "Base de datos temporalmente no disponible. Intenta de nuevo en unos segundos."},
    )


@app.exception_handler(ValueError)
async def handle_value_error(request: Request, exc: ValueError):
    logger.warning("Error de validación en %s: %s", request.url.path, exc)
    return JSONResponse(
        status_code=status.HTTP_400_BAD_REQUEST,
        content={"detail": str(exc)},
    )


@app.exception_handler(Exception)
async def handle_unexpected_error(request: Request, exc: Exception):
    if is_unique_violation(exc):
        return JSONResponse(
            status_code=status.HTTP_409_CONFLICT,
            content={"detail": "Conflicto de integridad: el registro ya existe."},
        )
    logger.exception("Error inesperado en %s", request.url.path)
    return JSONResponse(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        content={"detail": "Error interno del servidor."},
    )


app.include_router(auth_users.router)
app.include_router(core_finca.router)
app.include_router(campo_ops.router)
app.include_router(comercial_admin.router)


@app.get("/")
def root():
    return {
        "proyecto": "FincaControl",
        "estado": "API Online activa",
        "docs_interactivos": "/docs",
        "health_check": "/api/v1/health",
    }


@app.get("/api/v1/health", tags=["Salud e Infraestructura"])
def health_check():
    db_name = get_active_db_name()
    try:
        fincas = fetch_one("SELECT COUNT(*) AS total FROM CONFIGURACION_FINCA")
        cfg = fetch_one("SELECT nombre_finca FROM CONFIGURACION_FINCA LIMIT 1")
        tablas = fetch_one(
            "SELECT COUNT(*) AS total FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '_sqliteai_%'"
        )
        return {
            "status": "ok",
            "motor": "SQLite Local" if os.getenv("SQLITE_LOCAL_PATH", "").strip() else "SQLite Cloud",
            "base_datos": db_name,
            "tablas_activas": tablas["total"] if tablas else 0,
            "fincas_registradas": fincas["total"] if fincas else 0,
            "finca": cfg["nombre_finca"] if cfg else None,
        }
    except Exception as exc:
        logger.error("Health check falló contra %s: %s", db_name, exc)
        return JSONResponse(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            content={
                "status": "degraded",
                "base_datos": db_name,
                "detail": "No se pudo consultar la base de datos central.",
            },
        )
