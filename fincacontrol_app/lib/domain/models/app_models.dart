import 'dart:convert';

enum RolUsuario {
  administrador,
  operador;

  static RolUsuario fromApi(String raw) {
    return raw.toUpperCase() == 'ADMINISTRADOR'
        ? RolUsuario.administrador
        : RolUsuario.operador;
  }

  String get apiValue =>
      this == RolUsuario.administrador ? 'ADMINISTRADOR' : 'OPERADOR';

  String get etiqueta => this == RolUsuario.administrador
      ? 'Administrador'
      : 'Trabajador (Operador)';
}

class UsuarioSistema {
  final String idUsuario;
  final String nombreCompleto;
  final String? cedulaTelefono;
  final String cargoFinca;
  final String identificadorAcceso;
  final RolUsuario rol;
  final bool activo;
  final int? ultimoAccesoEn;

  const UsuarioSistema({
    required this.idUsuario,
    required this.nombreCompleto,
    this.cedulaTelefono,
    required this.cargoFinca,
    required this.identificadorAcceso,
    required this.rol,
    required this.activo,
    this.ultimoAccesoEn,
  });

  String get nombreCorto {
    final parts = nombreCompleto.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return identificadorAcceso;
    if (parts.length > 1 && parts[1].isNotEmpty) {
      return '${parts[0]} ${parts[1][0]}.';
    }
    return parts.first;
  }

  UsuarioSistema copyWith({
    String? nombreCompleto,
    String? cedulaTelefono,
    String? cargoFinca,
    String? identificadorAcceso,
    RolUsuario? rol,
    bool? activo,
    int? ultimoAccesoEn,
  }) {
    return UsuarioSistema(
      idUsuario: idUsuario,
      nombreCompleto: nombreCompleto ?? this.nombreCompleto,
      cedulaTelefono: cedulaTelefono ?? this.cedulaTelefono,
      cargoFinca: cargoFinca ?? this.cargoFinca,
      identificadorAcceso: identificadorAcceso ?? this.identificadorAcceso,
      rol: rol ?? this.rol,
      activo: activo ?? this.activo,
      ultimoAccesoEn: ultimoAccesoEn ?? this.ultimoAccesoEn,
    );
  }

  factory UsuarioSistema.fromJson(Map<String, dynamic> json) {
    return UsuarioSistema(
      idUsuario: json['id_usuario']?.toString() ?? '',
      nombreCompleto: json['nombre_completo']?.toString() ?? '',
      cedulaTelefono: json['cedula_telefono']?.toString(),
      cargoFinca: json['cargo_finca']?.toString() ?? 'Trabajador',
      identificadorAcceso: json['identificador_acceso']?.toString() ?? '',
      rol: RolUsuario.fromApi(json['rol']?.toString() ?? 'OPERADOR'),
      activo: json['activo'] == true || json['activo'] == 1,
      ultimoAccesoEn: json['ultimo_acceso_en'] is int
          ? json['ultimo_acceso_en'] as int
          : int.tryParse(json['ultimo_acceso_en']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
        'id_usuario': idUsuario,
        'nombre_completo': nombreCompleto,
        'cedula_telefono': cedulaTelefono,
        'cargo_finca': cargoFinca,
        'identificador_acceso': identificadorAcceso,
        'rol': rol.apiValue,
        'activo': activo,
        'ultimo_acceso_en': ultimoAccesoEn,
      };
}

/// Registro local de cuenta para autenticación sin internet (guarda solo el hash SHA-256, nunca texto plano).
class CuentaLocalCache {
  final UsuarioSistema usuario;
  final String? credencialHashOffline;

  const CuentaLocalCache({
    required this.usuario,
    this.credencialHashOffline,
  });

  CuentaLocalCache copyWith({
    UsuarioSistema? usuario,
    String? credencialHashOffline,
  }) {
    return CuentaLocalCache(
      usuario: usuario ?? this.usuario,
      credencialHashOffline:
          credencialHashOffline ?? this.credencialHashOffline,
    );
  }

  factory CuentaLocalCache.fromJson(Map<String, dynamic> json) {
    return CuentaLocalCache(
      usuario: UsuarioSistema.fromJson(
        (json['usuario'] as Map<String, dynamic>?) ?? json,
      ),
      credencialHashOffline: json['credencial_hash_offline']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'usuario': usuario.toJson(),
        'credencial_hash_offline': credencialHashOffline,
      };
}

class ConfiguracionFinca {
  final String nombreFinca;
  final String hierroOficial;
  final String propositoPrincipal;
  final String ubicacion;
  final double capacidadTanqueLitros;
  final double precioRefLeche;
  final double precioRefCarneKg;
  final int diasGestacionRef;
  final int diasAlertaSecado;

  const ConfiguracionFinca({
    required this.nombreFinca,
    required this.hierroOficial,
    required this.propositoPrincipal,
    required this.ubicacion,
    required this.capacidadTanqueLitros,
    required this.precioRefLeche,
    required this.precioRefCarneKg,
    this.diasGestacionRef = 283,
    this.diasAlertaSecado = 60,
  });

  factory ConfiguracionFinca.vaciaInicial() {
    return const ConfiguracionFinca(
      nombreFinca: 'Mi Finca',
      hierroOficial: '',
      propositoPrincipal: 'Doble Propósito',
      ubicacion: '',
      capacidadTanqueLitros: 2000.0,
      precioRefLeche: 0.45,
      precioRefCarneKg: 1.85,
    );
  }

  factory ConfiguracionFinca.fromJson(Map<String, dynamic> json) {
    return ConfiguracionFinca(
      nombreFinca: json['nombre_finca']?.toString() ?? 'Mi Finca',
      hierroOficial: json['hierro_oficial']?.toString() ?? '',
      propositoPrincipal:
          json['proposito_principal']?.toString() ?? 'Doble Propósito',
      ubicacion: json['ubicacion']?.toString() ?? '',
      capacidadTanqueLitros:
          (json['capacidad_tanque_litros'] as num?)?.toDouble() ?? 2000.0,
      precioRefLeche: (json['precio_ref_leche'] as num?)?.toDouble() ?? 0.45,
      precioRefCarneKg:
          (json['precio_ref_carne_kg'] as num?)?.toDouble() ?? 1.85,
      diasGestacionRef: (json['dias_gestacion_ref'] as num?)?.toInt() ?? 283,
      diasAlertaSecado: (json['dias_alerta_secado'] as num?)?.toInt() ?? 60,
    );
  }

  Map<String, dynamic> toJson() => {
        'nombre_finca': nombreFinca,
        'hierro_oficial': hierroOficial,
        'proposito_principal': propositoPrincipal,
        'ubicacion': ubicacion,
        'capacidad_tanque_litros': capacidadTanqueLitros,
        'precio_ref_leche': precioRefLeche,
        'precio_ref_carne_kg': precioRefCarneKg,
        'dias_gestacion_ref': diasGestacionRef,
        'dias_alerta_secado': diasAlertaSecado,
      };
}

class RazaBovina {
  final String idRaza;
  final String nombreRaza;
  final bool esPersonalizada;

  const RazaBovina({
    required this.idRaza,
    required this.nombreRaza,
    required this.esPersonalizada,
  });

  static List<RazaBovina> catalogoBaseInicial() => const [
        RazaBovina(idRaza: 'carora', nombreRaza: 'Carora', esPersonalizada: false),
        RazaBovina(idRaza: 'brahman', nombreRaza: 'Brahman', esPersonalizada: false),
        RazaBovina(idRaza: 'gyr', nombreRaza: 'Gyr Lechero', esPersonalizada: false),
        RazaBovina(
          idRaza: 'girolando',
          nombreRaza: 'Girolando',
          esPersonalizada: false,
        ),
        RazaBovina(
          idRaza: 'holstein',
          nombreRaza: 'Holstein',
          esPersonalizada: false,
        ),
        RazaBovina(
          idRaza: 'pardo-suizo',
          nombreRaza: 'Pardo Suizo',
          esPersonalizada: false,
        ),
        RazaBovina(
          idRaza: 'mestizo-dp',
          nombreRaza: 'Mestizo Doble Propósito',
          esPersonalizada: false,
        ),
      ];

  factory RazaBovina.fromJson(Map<String, dynamic> json) {
    return RazaBovina(
      idRaza: json['id_raza']?.toString() ?? '',
      nombreRaza: json['nombre_raza']?.toString() ?? '',
      esPersonalizada:
          json['es_personalizada'] == true || json['es_personalizada'] == 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'id_raza': idRaza,
        'nombre_raza': nombreRaza,
        'es_personalizada': esPersonalizada,
      };
}

class AnimalCache {
  final String idAnimal;
  final String numeroIdentificador;
  final String hierro;
  final String nombreAlias;
  final String sexo;
  final String nombreRaza;
  final String condicionFisiologica;
  final bool estaPrenada;
  final double ultimoPesoKg;
  final String? retiroLecheHasta;
  final String? retiroCarneHasta;
  final bool enRetiroLeche;
  final bool enRetiroCarne;

  const AnimalCache({
    required this.idAnimal,
    required this.numeroIdentificador,
    required this.hierro,
    required this.nombreAlias,
    required this.sexo,
    required this.nombreRaza,
    required this.condicionFisiologica,
    required this.estaPrenada,
    required this.ultimoPesoKg,
    this.retiroLecheHasta,
    this.retiroCarneHasta,
    required this.enRetiroLeche,
    required this.enRetiroCarne,
  });

  bool get tieneRetiroActivo => enRetiroLeche || enRetiroCarne;

  factory AnimalCache.fromApiJson(Map<String, dynamic> json) {
    final hoyIso = DateTime.now().toIso8601String().substring(0, 10);
    final retLeche = json['retiro_leche_hasta']?.toString() ??
        json['retiro_leche_vigente_hasta']?.toString();
    final retCarne = json['retiro_carne_hasta']?.toString() ??
        json['retiro_carne_vigente_hasta']?.toString();
    final activoLeche = json['en_retiro_leche'] == true ||
        (retLeche != null &&
            retLeche.isNotEmpty &&
            retLeche.compareTo(hoyIso) >= 0);
    final activoCarne = json['en_retiro_carne'] == true ||
        (retCarne != null &&
            retCarne.isNotEmpty &&
            retCarne.compareTo(hoyIso) >= 0);

    return AnimalCache(
      idAnimal: json['id_animal']?.toString() ?? '',
      numeroIdentificador: json['numero_identificador']?.toString() ?? '',
      hierro: json['hierro']?.toString() ?? '',
      nombreAlias: json['nombre_alias']?.toString() ?? '',
      sexo: json['sexo']?.toString() ?? 'Hembra',
      nombreRaza:
          json['nombre_raza']?.toString() ?? json['id_raza']?.toString() ?? '',
      condicionFisiologica: json['condicion_fisiologica']?.toString() ?? '',
      estaPrenada: json['esta_prenada'] == true || json['esta_prenada'] == 1,
      ultimoPesoKg: (json['peso_actual_kg'] as num?)?.toDouble() ??
          (json['ultimo_peso_kg'] as num?)?.toDouble() ??
          0.0,
      retiroLecheHasta: retLeche,
      retiroCarneHasta: retCarne,
      enRetiroLeche: activoLeche,
      enRetiroCarne: activoCarne,
    );
  }

  Map<String, Object?> toSqlMap(String syncedAt) => {
        'id_animal': idAnimal,
        'numero_identificador': numeroIdentificador,
        'hierro': hierro,
        'nombre_alias': nombreAlias,
        'sexo': sexo,
        'nombre_raza': nombreRaza,
        'condicion_fisiologica': condicionFisiologica,
        'esta_prenada': estaPrenada ? 1 : 0,
        'ultimo_peso_kg': ultimoPesoKg,
        'fecha_ultimo_pesaje': null,
        'retiro_leche_vigente_hasta': retiroLecheHasta,
        'retiro_carne_vigente_hasta': retiroCarneHasta,
        'sincronizado_en': syncedAt,
      };
}

class AlertaPrioritaria {
  final String titulo;
  final String descripcion;
  final String etiquetaDerecha;
  final bool esCritica;

  const AlertaPrioritaria({
    required this.titulo,
    required this.descripcion,
    required this.etiquetaDerecha,
    required this.esCritica,
  });

  factory AlertaPrioritaria.fromJson(Map<String, dynamic> json) {
    return AlertaPrioritaria(
      titulo: json['titulo']?.toString() ?? '',
      descripcion: json['descripcion']?.toString() ?? '',
      etiquetaDerecha: json['etiqueta_derecha']?.toString() ?? '',
      esCritica: json['es_critica'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'titulo': titulo,
        'descripcion': descripcion,
        'etiqueta_derecha': etiquetaDerecha,
        'es_critica': esCritica,
      };
}

class ResumenEjecutivoAdmin {
  final double lecheEnTanqueLitros;
  final double capacidadTanqueLitros;
  final double ordenadoHoyLitros;
  final int rebanoActivoTotal;
  final int hembrasPrenadas;
  final int beneficiadosEnCanal;
  final int animalesEnRetiroSanitario;
  final double utilidadEnCajaUsd;
  final List<AlertaPrioritaria> alertas;

  const ResumenEjecutivoAdmin({
    required this.lecheEnTanqueLitros,
    required this.capacidadTanqueLitros,
    required this.ordenadoHoyLitros,
    required this.rebanoActivoTotal,
    required this.hembrasPrenadas,
    required this.beneficiadosEnCanal,
    required this.animalesEnRetiroSanitario,
    required this.utilidadEnCajaUsd,
    required this.alertas,
  });

  /// Calcula un resumen local coherente cuando el dispositivo opera sin internet.
  factory ResumenEjecutivoAdmin.desdeEstadoLocal({
    required ConfiguracionFinca cfg,
    required List<AnimalCache> padron,
    double litrosOrdenadosColaHoy = 0.0,
    ResumenEjecutivoAdmin? previoCacheado,
  }) {
    final alertas = <AlertaPrioritaria>[];
    for (final a in padron) {
      if (a.tieneRetiroActivo) {
        alertas.add(
          AlertaPrioritaria(
            titulo: 'Animal #${a.numeroIdentificador} (${a.nombreAlias}) • En Retiro',
            descripcion:
                'Leche y/o carne bloqueadas para venta comercial hasta cumplir días de retiro.',
            etiquetaDerecha:
                'Fin: ${a.retiroCarneHasta ?? a.retiroLecheHasta ?? ''}',
            esCritica: true,
          ),
        );
      } else if (a.condicionFisiologica.toLowerCase().contains('seca') &&
          a.estaPrenada) {
        alertas.add(
          AlertaPrioritaria(
            titulo:
                'Vaca #${a.numeroIdentificador} (${a.nombreAlias}) • Vaca Seca (Preñada)',
            descripcion: 'Descanso de ubre activo previo al parto.',
            etiquetaDerecha: 'Gestación',
            esCritica: false,
          ),
        );
      }
    }

    final baseTanque = previoCacheado?.lecheEnTanqueLitros ?? 0.0;
    final baseHoy = previoCacheado?.ordenadoHoyLitros ?? 0.0;

    return ResumenEjecutivoAdmin(
      lecheEnTanqueLitros: baseTanque + litrosOrdenadosColaHoy,
      capacidadTanqueLitros: cfg.capacidadTanqueLitros,
      ordenadoHoyLitros: baseHoy + litrosOrdenadosColaHoy,
      rebanoActivoTotal: padron.length,
      hembrasPrenadas: padron.where((a) => a.estaPrenada).length,
      beneficiadosEnCanal: previoCacheado?.beneficiadosEnCanal ?? 0,
      animalesEnRetiroSanitario:
          padron.where((a) => a.tieneRetiroActivo).length,
      utilidadEnCajaUsd: previoCacheado?.utilidadEnCajaUsd ?? 0.0,
      alertas: alertas.isNotEmpty ? alertas : (previoCacheado?.alertas ?? []),
    );
  }

  factory ResumenEjecutivoAdmin.fromApiJson(Map<String, dynamic> json) {
    final est = (json['estado_finca'] as Map<String, dynamic>?) ?? {};
    final al = (json['alertas_prioritarias'] as Map<String, dynamic>?) ?? {};
    final retiros = (al['retiros_sanitarios'] as List<dynamic>?) ?? [];
    final secas = (al['vacas_secas_gestacion'] as List<dynamic>?) ?? [];
    final guardadas = (json['alertas_serializadas'] as List<dynamic>?) ?? [];

    final listaAlertas = <AlertaPrioritaria>[];
    if (guardadas.isNotEmpty) {
      for (final g in guardadas) {
        listaAlertas.add(
          AlertaPrioritaria.fromJson(g as Map<String, dynamic>),
        );
      }
    } else {
      for (final r in retiros) {
        final m = r as Map<String, dynamic>;
        listaAlertas.add(
          AlertaPrioritaria(
            titulo:
                'Animal #${m['numero_identificador']} (${m['nombre_alias']}) • ${m['producto_usado']}',
            descripcion:
                'Leche y carne bloqueadas para venta comercial hasta cumplir días de retiro.',
            etiquetaDerecha:
                'Fin: ${m['fecha_fin_retiro_carne'] ?? m['fecha_fin_retiro_leche'] ?? ''}',
            esCritica: true,
          ),
        );
      }
      for (final s in secas) {
        final m = s as Map<String, dynamic>;
        listaAlertas.add(
          AlertaPrioritaria(
            titulo:
                'Vaca #${m['numero_identificador']} (${m['nombre_alias']}) • Vaca Seca (Preñada)',
            descripcion:
                'Gestación en último tercio antes del parto. Descanso de ubre activo.',
            etiquetaDerecha: 'Último tercio',
            esCritica: false,
          ),
        );
      }
    }

    return ResumenEjecutivoAdmin(
      lecheEnTanqueLitros:
          (est['leche_en_tanque_litros'] as num?)?.toDouble() ?? 0.0,
      capacidadTanqueLitros:
          (est['capacidad_tanque_litros'] as num?)?.toDouble() ?? 2000.0,
      ordenadoHoyLitros:
          (est['ordenado_hoy_litros'] as num?)?.toDouble() ?? 0.0,
      rebanoActivoTotal: (est['rebano_activo_total'] as num?)?.toInt() ?? 0,
      hembrasPrenadas: (est['hembras_prenadas'] as num?)?.toInt() ?? 0,
      beneficiadosEnCanal:
          (est['beneficiados_en_canal'] as num?)?.toInt() ?? 0,
      animalesEnRetiroSanitario:
          (est['animales_en_retiro_sanitario'] as num?)?.toInt() ?? 0,
      utilidadEnCajaUsd:
          (est['utilidad_en_caja_usd'] as num?)?.toDouble() ?? 0.0,
      alertas: listaAlertas,
    );
  }

  Map<String, dynamic> toJson() => {
        'estado_finca': {
          'leche_en_tanque_litros': lecheEnTanqueLitros,
          'capacidad_tanque_litros': capacidadTanqueLitros,
          'ordenado_hoy_litros': ordenadoHoyLitros,
          'rebano_activo_total': rebanoActivoTotal,
          'hembras_prenadas': hembrasPrenadas,
          'beneficiados_en_canal': beneficiadosEnCanal,
          'animales_en_retiro_sanitario': animalesEnRetiroSanitario,
          'utilidad_en_caja_usd': utilidadEnCajaUsd,
        },
        'alertas_serializadas': alertas.map((a) => a.toJson()).toList(),
      };
}

class OperacionColaCampo {
  final String claveEnvioOrigen;
  final String tipoOperacion;
  final String endpointDestino;
  final Map<String, dynamic> payload;
  final String fechaHoraCapturaIso;
  final String estadoEnvio;
  final int reintentos;
  final String? detalleError;

  const OperacionColaCampo({
    required this.claveEnvioOrigen,
    required this.tipoOperacion,
    required this.endpointDestino,
    required this.payload,
    required this.fechaHoraCapturaIso,
    this.estadoEnvio = 'PENDIENTE',
    this.reintentos = 0,
    this.detalleError,
  });

  Map<String, Object?> toSqlMap() => {
        'clave_envio_origen': claveEnvioOrigen,
        'tipo_operacion': tipoOperacion,
        'endpoint_destino': endpointDestino,
        'payload_json': jsonEncode(payload),
        'fecha_hora_captura': fechaHoraCapturaIso,
        'estado_envio': estadoEnvio,
        'reintentos': reintentos,
        'detalle_error': detalleError,
      };

  factory OperacionColaCampo.fromSqlMap(Map<String, Object?> map) {
    final decoded = jsonDecode(map['payload_json']?.toString() ?? '{}');
    return OperacionColaCampo(
      claveEnvioOrigen: map['clave_envio_origen']?.toString() ?? '',
      tipoOperacion: map['tipo_operacion']?.toString() ?? 'ORDENO',
      endpointDestino: map['endpoint_destino']?.toString() ?? '',
      payload: decoded is Map<String, dynamic> ? decoded : {},
      fechaHoraCapturaIso: map['fecha_hora_captura']?.toString() ?? '',
      estadoEnvio: map['estado_envio']?.toString() ?? 'PENDIENTE',
      reintentos: (map['reintentos'] as int?) ?? 0,
      detalleError: map['detalle_error']?.toString(),
    );
  }
}
