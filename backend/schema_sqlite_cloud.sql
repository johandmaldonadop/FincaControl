-- ============================================================================
-- FINCACONTROL — ESQUEMA OFICIAL SQLITE CLOUD MULTI-FINCA (14 TABLAS + 3 TRIGGERS)
-- Aislamiento por id_finca y unicidad global de identificador_acceso
-- ============================================================================

PRAGMA foreign_keys = ON;

-- 1. CONFIGURACION_FINCA (Una fila aislada por cada Finca registrada)
CREATE TABLE IF NOT EXISTS CONFIGURACION_FINCA (
    id_finca TEXT PRIMARY KEY,
    nombre_finca TEXT NOT NULL,
    hierro_oficial TEXT NOT NULL,
    proposito_principal TEXT NOT NULL CHECK (proposito_principal IN ('Doble Propósito', 'Leche', 'Carne')),
    ubicacion TEXT,
    capacidad_tanque_litros REAL NOT NULL DEFAULT 2000.0 CHECK (capacidad_tanque_litros > 0),
    precio_ref_leche REAL NOT NULL DEFAULT 0.45 CHECK (precio_ref_leche > 0),
    precio_ref_carne_kg REAL NOT NULL DEFAULT 1.85 CHECK (precio_ref_carne_kg > 0),
    dias_gestacion_ref INTEGER NOT NULL DEFAULT 283,
    dias_alerta_secado INTEGER NOT NULL DEFAULT 60,
    actualizado_en INTEGER NOT NULL
);

-- 2. USUARIOS (Unicidad global insensible a mayúsculas en identificador_acceso)
CREATE TABLE IF NOT EXISTS USUARIOS (
    id_usuario TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    nombre_completo TEXT NOT NULL,
    cedula_telefono TEXT,
    cargo_finca TEXT NOT NULL,
    identificador_acceso TEXT NOT NULL UNIQUE,
    credencial_hash TEXT NOT NULL,
    rol TEXT NOT NULL CHECK (rol IN ('ADMINISTRADOR', 'OPERADOR')),
    activo INTEGER NOT NULL DEFAULT 1 CHECK (activo IN (0, 1)),
    creado_por_usuario TEXT REFERENCES USUARIOS(id_usuario),
    ultimo_acceso_en INTEGER,
    creado_en INTEGER NOT NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_usuarios_login_ci
    ON USUARIOS(LOWER(identificador_acceso));

CREATE INDEX IF NOT EXISTS idx_usuarios_finca
    ON USUARIOS(id_finca, activo);

-- 3. CATALOGO_RAZAS (Razas base globales id_finca IS NULL + personalizadas por finca)
CREATE TABLE IF NOT EXISTS CATALOGO_RAZAS (
    id_raza TEXT PRIMARY KEY,
    id_finca TEXT,
    nombre_raza TEXT NOT NULL,
    es_personalizada INTEGER NOT NULL DEFAULT 0 CHECK (es_personalizada IN (0, 1)),
    creado_en INTEGER NOT NULL
);

-- 4. ANIMALES (Censo Central del Rebaño aislado por id_finca)
CREATE TABLE IF NOT EXISTS ANIMALES (
    id_animal TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    numero_identificador TEXT NOT NULL,
    hierro TEXT NOT NULL,
    nombre_alias TEXT NOT NULL DEFAULT '',
    sexo TEXT NOT NULL CHECK (sexo IN ('Hembra', 'Macho')),
    fecha_nacimiento TEXT,
    id_raza TEXT NOT NULL REFERENCES CATALOGO_RAZAS(id_raza),
    id_lote TEXT,
    proposito TEXT NOT NULL CHECK (proposito IN ('Doble Propósito', 'Leche', 'Carne / Ceba')),
    condicion_fisiologica TEXT NOT NULL CHECK (
        condicion_fisiologica IN (
            'Becerro', 'Becerra', 'Maute', 'Mauta',
            'Novillo', 'Novillo / Torete', 'Novilla', 'Novilla de vientre',
            'Toro', 'Toro Reproductor', 'Vaca parida', 'Vaca escotera', 'Vaca seca'
        )
    ),
    esta_prenada INTEGER NOT NULL DEFAULT 0 CHECK (esta_prenada IN (0, 1)),
    fecha_ultimo_servicio TEXT,
    tipo_servicio_actual TEXT,
    id_padrote_actual TEXT REFERENCES ANIMALES(id_animal),
    id_toro_inseminacion_actual TEXT,
    fecha_ultimo_parto TEXT,
    id_madre TEXT REFERENCES ANIMALES(id_animal),
    id_padre TEXT REFERENCES ANIMALES(id_animal),
    peso_actual_kg REAL NOT NULL CHECK (peso_actual_kg > 0),
    estado_actual TEXT NOT NULL DEFAULT 'Activo' CHECK (
        estado_actual IN ('Activo', 'Desincorporado / Canal', 'Muerto', 'Vendido Vivo')
    ),
    fecha_baja TEXT,
    causa_baja TEXT,
    observaciones_baja TEXT,
    creado_en INTEGER NOT NULL,
    actualizado_en INTEGER NOT NULL
);

-- 15. LOTES (Ubicación física de ganado y conteo por lote aislado por id_finca)
CREATE TABLE IF NOT EXISTS LOTES (
    id_lote TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    nombre_lote TEXT NOT NULL,
    tipo_lote TEXT NOT NULL DEFAULT 'General',
    descripcion TEXT,
    activo INTEGER NOT NULL DEFAULT 1 CHECK (activo IN (0, 1)),
    creado_en INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_lotes_finca
    ON LOTES(id_finca, activo);

-- 16. TOROS_INSEMINACION (Catálogo de toros / pajuelas de IA aislado por id_finca)
CREATE TABLE IF NOT EXISTS TOROS_INSEMINACION (
    id_toro_ia TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    codigo_pajuela TEXT NOT NULL,
    nombre_toro TEXT NOT NULL,
    raza TEXT NOT NULL,
    procedencia TEXT,
    dosis_disponibles INTEGER,
    activo INTEGER NOT NULL DEFAULT 1 CHECK (activo IN (0, 1)),
    creado_en INTEGER NOT NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_toro_ia_finca_codigo
    ON TOROS_INSEMINACION(id_finca, LOWER(codigo_pajuela));

CREATE UNIQUE INDEX IF NOT EXISTS uq_numero_id_activo
    ON ANIMALES(id_finca, numero_identificador)
    WHERE estado_actual = 'Activo';

CREATE INDEX IF NOT EXISTS idx_animales_estado_condicion
    ON ANIMALES(id_finca, estado_actual, condicion_fisiologica);

CREATE INDEX IF NOT EXISTS idx_animales_genealogia
    ON ANIMALES(id_madre, id_padre);

-- 5. TANQUE_LECHE (Un tanque comercial independiente por cada id_finca)
CREATE TABLE IF NOT EXISTS TANQUE_LECHE (
    id_tanque TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    capacidad_maxima_litros REAL NOT NULL CHECK (capacidad_maxima_litros > 0),
    litros_disponibles REAL NOT NULL DEFAULT 0.0 CHECK (litros_disponibles >= 0),
    temperatura_celsius REAL DEFAULT 4.0,
    ultima_actualizacion INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_tanque_finca
    ON TANQUE_LECHE(id_finca);

-- 6. TRANSACCIONES_FINANCIERAS (Caja Operativa aislada por id_finca)
CREATE TABLE IF NOT EXISTS TRANSACCIONES_FINANCIERAS (
    id_transaccion TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    id_usuario TEXT NOT NULL REFERENCES USUARIOS(id_usuario),
    tipo_movimiento TEXT NOT NULL CHECK (tipo_movimiento IN ('Ingreso', 'Egreso')),
    categoria TEXT NOT NULL,
    monto REAL NOT NULL CHECK (monto > 0),
    fecha_transaccion TEXT NOT NULL,
    descripcion TEXT NOT NULL,
    creado_en INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_finanzas_fecha_tipo
    ON TRANSACCIONES_FINANCIERAS(id_finca, fecha_transaccion DESC, tipo_movimiento);

-- 7. REGISTROS_ORDENO (Producción Diaria de Leche)
CREATE TABLE IF NOT EXISTS REGISTROS_ORDENO (
    id_ordeno TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    clave_envio_origen TEXT NOT NULL UNIQUE,
    id_animal TEXT NOT NULL REFERENCES ANIMALES(id_animal),
    fecha_hora TEXT NOT NULL,
    jornada TEXT NOT NULL CHECK (jornada IN ('Mañana', 'Tarde')),
    cantidad_litros REAL NOT NULL CHECK (cantidad_litros > 0),
    es_descarte INTEGER NOT NULL DEFAULT 0 CHECK (es_descarte IN (0, 1)),
    id_tanque TEXT REFERENCES TANQUE_LECHE(id_tanque),
    id_usuario TEXT NOT NULL REFERENCES USUARIOS(id_usuario),
    creado_en INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_ordeno_animal_fecha
    ON REGISTROS_ORDENO(id_finca, id_animal, fecha_hora DESC);

-- 8. VENTAS_LECHE (Despacho Comercial de Leche)
CREATE TABLE IF NOT EXISTS VENTAS_LECHE (
    id_venta_leche TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    id_tanque TEXT NOT NULL REFERENCES TANQUE_LECHE(id_tanque),
    id_transaccion TEXT NOT NULL UNIQUE REFERENCES TRANSACCIONES_FINANCIERAS(id_transaccion),
    fecha_despacho TEXT NOT NULL,
    litros_vendidos REAL NOT NULL CHECK (litros_vendidos > 0),
    precio_unitario_litro REAL NOT NULL CHECK (precio_unitario_litro > 0),
    monto_total REAL NOT NULL CHECK (monto_total > 0),
    comprador_destino TEXT NOT NULL,
    id_usuario TEXT NOT NULL REFERENCES USUARIOS(id_usuario),
    creado_en INTEGER NOT NULL
);

-- 9. REGISTROS_PESAJE (Control Ponderal y GDP)
CREATE TABLE IF NOT EXISTS REGISTROS_PESAJE (
    id_pesaje TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    clave_envio_origen TEXT NOT NULL UNIQUE,
    id_animal TEXT NOT NULL REFERENCES ANIMALES(id_animal),
    fecha_pesaje TEXT NOT NULL,
    peso_kg REAL NOT NULL CHECK (peso_kg > 0),
    peso_previo_kg REAL DEFAULT 0.0,
    dias_transcurridos INTEGER DEFAULT 0,
    gdp_kg_dia REAL DEFAULT 0.0,
    desempeno TEXT NOT NULL CHECK (desempeno IN ('Excelente', 'Normal', 'Estancado', 'Inicial')),
    id_usuario TEXT NOT NULL REFERENCES USUARIOS(id_usuario),
    creado_en INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_pesaje_animal_fecha
    ON REGISTROS_PESAJE(id_finca, id_animal, fecha_pesaje DESC);

-- 10. VENTAS_CANAL (Beneficio en Matadero y Liberación de N° Identificador)
CREATE TABLE IF NOT EXISTS VENTAS_CANAL (
    id_venta_canal TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    id_animal TEXT NOT NULL UNIQUE REFERENCES ANIMALES(id_animal),
    id_transaccion TEXT NOT NULL UNIQUE REFERENCES TRANSACCIONES_FINANCIERAS(id_transaccion),
    id_numero_liberado TEXT NOT NULL,
    fecha_beneficio TEXT NOT NULL,
    peso_vivo_kg REAL NOT NULL CHECK (peso_vivo_kg > 0),
    rendimiento_canal_pct REAL NOT NULL CHECK (rendimiento_canal_pct > 0 AND rendimiento_canal_pct <= 100),
    peso_canal_kg REAL NOT NULL CHECK (peso_canal_kg > 0),
    precio_kg REAL NOT NULL CHECK (precio_kg > 0),
    monto_total REAL NOT NULL CHECK (monto_total > 0),
    comprador_matadero TEXT NOT NULL,
    id_usuario TEXT NOT NULL REFERENCES USUARIOS(id_usuario),
    creado_en INTEGER NOT NULL
);

-- 11. EVENTOS_SANITARIOS (Tratamientos Médicos y Tiempos de Retiro)
CREATE TABLE IF NOT EXISTS EVENTOS_SANITARIOS (
    id_evento_sanitario TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    clave_envio_origen TEXT NOT NULL UNIQUE,
    tipo_evento TEXT NOT NULL,
    producto_usado TEXT NOT NULL,
    dias_retiro_leche INTEGER NOT NULL DEFAULT 0 CHECK (dias_retiro_leche >= 0),
    dias_retiro_carne INTEGER NOT NULL DEFAULT 0 CHECK (dias_retiro_carne >= 0),
    fecha_aplicacion TEXT NOT NULL,
    fecha_fin_retiro_leche TEXT NOT NULL,
    fecha_fin_retiro_carne TEXT NOT NULL,
    dosis_via TEXT,
    responsable_sanitario TEXT,
    id_usuario TEXT NOT NULL REFERENCES USUARIOS(id_usuario),
    creado_en INTEGER NOT NULL
);

-- 12. ANIMAL_EVENTOS_SANITARIOS (Tabla de Unión N:M Lote/Individual)
CREATE TABLE IF NOT EXISTS ANIMAL_EVENTOS_SANITARIOS (
    id TEXT PRIMARY KEY,
    id_animal TEXT NOT NULL REFERENCES ANIMALES(id_animal),
    id_evento_sanitario TEXT NOT NULL REFERENCES EVENTOS_SANITARIOS(id_evento_sanitario),
    retiro_vigente INTEGER NOT NULL DEFAULT 1 CHECK (retiro_vigente IN (0, 1))
);

CREATE INDEX IF NOT EXISTS idx_animal_eventos_sanitarios_animal
    ON ANIMAL_EVENTOS_SANITARIOS(id_animal, retiro_vigente);

-- 13. EVENTOS_REPRODUCTIVOS (Ciclo Reproductivo y Alta Automática de Crías)
CREATE TABLE IF NOT EXISTS EVENTOS_REPRODUCTIVOS (
    id_evento_reproductivo TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    clave_envio_origen TEXT NOT NULL UNIQUE,
    id_hembra TEXT NOT NULL REFERENCES ANIMALES(id_animal),
    tipo_evento TEXT NOT NULL CHECK (
        tipo_evento IN ('Celo', 'Inseminación / Monta', 'Diagnóstico Preñez', 'Secado', 'Parto', 'Aborto')
    ),
    tipo_servicio TEXT,
    id_macho TEXT REFERENCES ANIMALES(id_animal),
    id_toro_inseminacion TEXT REFERENCES TOROS_INSEMINACION(id_toro_ia),
    fecha_evento TEXT NOT NULL,
    resultado TEXT NOT NULL,
    fecha_estimada_parto TEXT,
    fecha_alerta_secado TEXT,
    id_cria_generada TEXT REFERENCES ANIMALES(id_animal),
    observaciones TEXT,
    id_usuario TEXT NOT NULL REFERENCES USUARIOS(id_usuario),
    creado_en INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_repro_hembra_fecha
    ON EVENTOS_REPRODUCTIVOS(id_finca, id_hembra, fecha_evento DESC);

-- 14. HISTORIAL_ACCIONES (Bitácora de Auditoría Inmutable Append-Only)
CREATE TABLE IF NOT EXISTS HISTORIAL_ACCIONES (
    id_historial TEXT PRIMARY KEY,
    id_finca TEXT NOT NULL DEFAULT 'finca-01',
    id_usuario TEXT NOT NULL REFERENCES USUARIOS(id_usuario),
    rol_momento TEXT NOT NULL,
    modulo TEXT NOT NULL,
    tipo_accion TEXT NOT NULL,
    entidad_afectada TEXT NOT NULL,
    id_entidad_afectada TEXT NOT NULL,
    datos_json TEXT NOT NULL,
    origen_conectividad TEXT NOT NULL CHECK (origen_conectividad IN ('ONLINE_DIRECTO', 'OFFLINE_SINCRONIZADO')),
    fecha_hora_campo INTEGER NOT NULL,
    fecha_hora_servidor INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_historial_fecha
    ON HISTORIAL_ACCIONES(id_finca, fecha_hora_servidor DESC);

CREATE INDEX IF NOT EXISTS idx_historial_modulo_rol
    ON HISTORIAL_ACCIONES(id_finca, modulo, rol_momento);

-- ============================================================================
-- TRIGGERS NATIVOS EN SQLITE CLOUD
-- ============================================================================

CREATE TRIGGER IF NOT EXISTS trg_cloud_acumular_leche_tanque
AFTER INSERT ON REGISTROS_ORDENO
FOR EACH ROW
WHEN NEW.es_descarte = 0 AND NEW.id_tanque IS NOT NULL
BEGIN
    UPDATE TANQUE_LECHE
    SET litros_disponibles = litros_disponibles + NEW.cantidad_litros,
        ultima_actualizacion = NEW.creado_en
    WHERE id_tanque = NEW.id_tanque;
END;

CREATE TRIGGER IF NOT EXISTS trg_cloud_descontar_leche_tanque
AFTER INSERT ON VENTAS_LECHE
FOR EACH ROW
BEGIN
    UPDATE TANQUE_LECHE
    SET litros_disponibles = MAX(0.0, litros_disponibles - NEW.litros_vendidos),
        ultima_actualizacion = NEW.creado_en
    WHERE id_tanque = NEW.id_tanque;
END;

CREATE TRIGGER IF NOT EXISTS trg_cloud_desincorporar_animal_canal
AFTER INSERT ON VENTAS_CANAL
FOR EACH ROW
BEGIN
    UPDATE ANIMALES
    SET estado_actual = 'Desincorporado / Canal',
        actualizado_en = NEW.creado_en
    WHERE id_animal = NEW.id_animal;
END;
