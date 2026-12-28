from datetime import date, datetime
from typing import Annotated, Any, Dict, List, Optional

from pydantic import AfterValidator, BaseModel, Field


def _validate_iso_date_str(value: str) -> str:
    clean = value.strip()
    if len(clean) < 10:
        raise ValueError("La fecha debe usar formato ISO válido (AAAA-MM-DD o ISO-8601).")
    try:
        date.fromisoformat(clean[:10])
    except ValueError:
        try:
            datetime.fromisoformat(clean.replace("Z", "+00:00"))
        except ValueError as exc:
            raise ValueError(
                f"Fecha ISO inválida: '{value}'. Usa formato AAAA-MM-DD o ISO-8601."
            ) from exc
    return clean


IsoDateStr = Annotated[str, AfterValidator(_validate_iso_date_str)]


class LoginRequest(BaseModel):
    identificador_acceso: str
    credencial: str


class RefreshTokenRequest(BaseModel):
    refresh_token: str


class CrearUsuarioRequest(BaseModel):
    id_usuario: Optional[str] = None
    nombre_completo: str
    cedula_telefono: Optional[str] = None
    cargo_finca: str
    identificador_acceso: str
    credencial: str = Field(min_length=4)
    rol: str = Field(pattern="^(ADMINISTRADOR|OPERADOR)$")


class ActualizarUsuarioRequest(BaseModel):
    nombre_completo: Optional[str] = None
    cedula_telefono: Optional[str] = None
    cargo_finca: Optional[str] = None
    rol: Optional[str] = Field(default=None, pattern="^(ADMINISTRADOR|OPERADOR)$")
    nueva_credencial: Optional[str] = None


class EstadoUsuarioRequest(BaseModel):
    activo: bool


class ConfiguracionUpdateRequest(BaseModel):
    nombre_finca: str
    hierro_oficial: str
    proposito_principal: str
    ubicacion: Optional[str] = None
    capacidad_tanque_litros: float = Field(gt=0)
    precio_ref_leche: float = Field(gt=0)
    precio_ref_carne_kg: float = Field(gt=0)
    dias_gestacion_ref: int = Field(default=283, ge=200, le=340)
    dias_alerta_secado: int = Field(default=60, ge=15, le=120)


class BootstrapInicialRequest(BaseModel):
    id_usuario: Optional[str] = None
    nombre_completo: str
    cedula_telefono: Optional[str] = None
    cargo_finca: str = "Propietario / Administrador General"
    identificador_acceso: str
    credencial: str = Field(min_length=4)
    configuracion: ConfiguracionUpdateRequest
    origen_conectividad: str = "ONLINE_DIRECTO"
    fecha_hora_campo: Optional[int] = None


class CrearRazaRequest(BaseModel):
    nombre_raza: str


class CrearLoteRequest(BaseModel):
    id_lote: Optional[str] = None
    nombre_lote: str
    tipo_lote: str = "General"
    descripcion: Optional[str] = None


class AsignarLoteAnimalRequest(BaseModel):
    id_lote: Optional[str] = None


class RegistrarFallecimientoRequest(BaseModel):
    fecha_fallecimiento: IsoDateStr
    causa: str
    observaciones: Optional[str] = None


class CrearToroInseminacionRequest(BaseModel):
    id_toro_ia: Optional[str] = None
    codigo_pajuela: str
    nombre_toro: str
    raza: str
    procedencia: Optional[str] = None
    dosis_disponibles: Optional[int] = Field(default=None, ge=0)


class CrearAnimalRequest(BaseModel):
    id_animal: Optional[str] = None
    numero_identificador: str
    hierro: Optional[str] = None
    nombre_alias: str = ""
    sexo: str = Field(pattern="^(Hembra|Macho)$")
    fecha_nacimiento: Optional[IsoDateStr] = None
    id_raza: str
    id_lote: Optional[str] = None
    proposito: str = "Doble Propósito"
    condicion_fisiologica: str
    esta_prenada: bool = False
    fecha_ultimo_servicio: Optional[IsoDateStr] = None
    tipo_servicio_actual: Optional[str] = None
    numero_padrote_servicio: Optional[str] = None
    id_toro_inseminacion_actual: Optional[str] = None
    fecha_ultimo_parto: Optional[IsoDateStr] = None
    numero_madre: Optional[str] = None
    numero_padre: Optional[str] = None
    peso_actual_kg: float = Field(gt=0)


class OrdenoCampoRequest(BaseModel):
    clave_envio_origen: str
    id_animal: Optional[str] = None
    numero_identificador: Optional[str] = None
    fecha_hora: IsoDateStr
    jornada: str = Field(pattern="^(Mañana|Tarde)$")
    cantidad_litros: float = Field(gt=0)
    origen_conectividad: str = "ONLINE_DIRECTO"
    fecha_hora_campo: Optional[int] = None


class PesajeCampoRequest(BaseModel):
    clave_envio_origen: str
    id_animal: Optional[str] = None
    numero_identificador: Optional[str] = None
    fecha_pesaje: IsoDateStr
    peso_kg: float = Field(gt=0)
    origen_conectividad: str = "ONLINE_DIRECTO"
    fecha_hora_campo: Optional[int] = None


class SanidadCampoRequest(BaseModel):
    clave_envio_origen: str
    ids_animales: Optional[List[str]] = None
    numero_identificador: Optional[str] = None
    tipo_evento: str
    producto_usado: str
    dias_retiro_leche: int = Field(default=0, ge=0)
    dias_retiro_carne: int = Field(default=0, ge=0)
    fecha_aplicacion: IsoDateStr
    dosis_via: Optional[str] = None
    responsable_sanitario: Optional[str] = None
    origen_conectividad: str = "ONLINE_DIRECTO"
    fecha_hora_campo: Optional[int] = None


class DatosCriaParto(BaseModel):
    id_animal: Optional[str] = None
    numero_identificador: str
    hierro: Optional[str] = None
    nombre_alias: str = ""
    sexo: str = Field(pattern="^(Hembra|Macho)$")
    id_raza: str
    id_lote: Optional[str] = None
    peso_nacer_kg: float = Field(gt=0)


class ReproduccionCampoRequest(BaseModel):
    clave_envio_origen: str
    id_hembra: Optional[str] = None
    numero_hembra: Optional[str] = None
    tipo_evento: str
    tipo_servicio: Optional[str] = None
    id_macho: Optional[str] = None
    numero_macho: Optional[str] = None
    id_toro_inseminacion: Optional[str] = None
    fecha_evento: IsoDateStr
    resultado: str
    observaciones: Optional[str] = None
    datos_cria: Optional[DatosCriaParto] = None
    origen_conectividad: str = "ONLINE_DIRECTO"
    fecha_hora_campo: Optional[int] = None


class OperacionLoteItem(BaseModel):
    clave_envio_origen: str
    tipo_operacion: str = Field(pattern="^(ORDENO|PESAJE|SANIDAD|REPRODUCCION)$")
    payload: Dict[str, Any]
    fecha_hora_captura: Optional[int] = None


class SincronizarLoteRequest(BaseModel):
    operaciones: List[OperacionLoteItem]


class VentaLecheRequest(BaseModel):
    fecha_despacho: IsoDateStr
    litros_vendidos: float = Field(gt=0)
    precio_unitario_litro: float = Field(gt=0)
    comprador_destino: str


class VentaCanalRequest(BaseModel):
    id_animal: Optional[str] = None
    numero_identificador: Optional[str] = None
    fecha_beneficio: IsoDateStr
    peso_vivo_kg: float = Field(gt=0)
    rendimiento_canal_pct: float = Field(default=53.0, gt=0, le=100)
    precio_kg: float = Field(gt=0)
    comprador_matadero: str


class TransaccionFinancieraRequest(BaseModel):
    tipo_movimiento: str = Field(pattern="^(Ingreso|Egreso)$")
    categoria: str
    monto: float = Field(gt=0)
    fecha_transaccion: IsoDateStr
    descripcion: str
