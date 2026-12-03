from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .database import fetch_one
from .routers import auth_users, campo_ops, comercial_admin, core_finca

app = FastAPI(
    title="FincaControl API Central (SQLite Cloud)",
    description=(
        "API REST /api/v1 para FincaControl (Ganadería Doble Propósito). "
        "Conectada a SQLite Cloud como Fuente Única de Verdad con soporte RBAC (Propuesta A) "
        "y sincronización idempotente de Cola Offline de Campo."
    ),
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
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
    cfg = fetch_one("SELECT nombre_finca, hierro_oficial FROM CONFIGURACION_FINCA WHERE id_config = 1")
    tablas = fetch_one(
        "SELECT COUNT(*) AS total FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '_sqliteai_%'"
    )
    return {
        "status": "ok",
        "motor": "SQLite Cloud",
        "base_datos": "fincacontrol.sqlite",
        "tablas_activas": tablas["total"] if tablas else 0,
        "finca": cfg["nombre_finca"] if cfg else None,
    }
