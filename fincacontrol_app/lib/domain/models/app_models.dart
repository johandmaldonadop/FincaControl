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
        RazaBovina(
          idRaza: 'gyr-mestizo',
          nombreRaza: 'Gyr Mestizo',
          esPersonalizada: false,
        ),
        RazaBovina(
          idRaza: 'carora-f1',
          nombreRaza: 'Carora F1',
          esPersonalizada: false,
        ),
        RazaBovina(
          idRaza: 'brahman',
          nombreRaza: 'Brahman',
          esPersonalizada: false,
        ),
        RazaBovina(
          idRaza: 'brahman-rojo',
          nombreRaza: 'Brahman Rojo',
          esPersonalizada: false,
        ),
        RazaBovina(
          idRaza: 'guzera',
          nombreRaza: 'Guzerá',
          esPersonalizada: false,
        ),
        RazaBovina(
          idRaza: 'pardo-suizo',
          nombreRaza: 'Pardo Suizo',
          esPersonalizada: false,
        ),
        RazaBovina(
          idRaza: 'senepol',
          nombreRaza: 'Senepol',
          esPersonalizada: false,
        ),
        RazaBovina(
          idRaza: 'romosinuano',
          nombreRaza: 'Romosinuano',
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

/// Reglas zootécnicas venezolanas de clasificación fisiológica y validación de preñez.
class ReglasZootecnicas {
  static const List<String> condicionesHembra = [
    'Vaca parida',
    'Novilla de vientre',
    'Vaca escotera',
    'Vaca seca',
    'Mauta',
    'Becerra',
  ];

  static const List<String> condicionesMacho = [
    'Becerro',
    'Maute',
    'Novillo / Torete',
    'Toro Reproductor',
  ];

  static List<String> condicionesPorSexo(String sexo) =>
      sexo == 'Macho' ? condicionesMacho : condicionesHembra;

  /// Solo Vacas y Novillas admiten estado de preñez.
  static bool admitePrenez(String sexo, String condicion) {
    if (sexo == 'Macho') return false;
    final c = condicion.toLowerCase();
    if (c.contains('becerra') || c.contains('mauta')) return false;
    return true;
  }

  /// Vaca escotera y Vaca seca están preñadas por definición zootécnica.
  static bool prenezObligatoria(String sexo, String condicion) {
    if (sexo == 'Macho') return false;
    final c = condicion.toLowerCase();
    return c.contains('escotera') || c.contains('seca');
  }

  static bool normalizarPrenez({
    required String sexo,
    required String condicion,
    required bool valorSolicitado,
  }) {
    if (!admitePrenez(sexo, condicion)) return false;
    if (prenezObligatoria(sexo, condicion)) return true;
    return valorSolicitado;
  }
}

class AnimalCache {
  final String idAnimal;
  final String numeroIdentificador;
  final String hierro;
  final String nombreAlias;
  final String sexo;
  final String idRaza;
  final String nombreRaza;
  final String proposito;
  final String condicionFisiologica;
  final bool estaPrenada;
  final double ultimoPesoKg;
  final String? fechaUltimoPesaje;
  final String? numeroMadre;
  final String? numeroPadre;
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
    this.idRaza = '',
    required this.nombreRaza,
    this.proposito = 'Doble Propósito',
    required this.condicionFisiologica,
    required this.estaPrenada,
    required this.ultimoPesoKg,
    this.fechaUltimoPesaje,
    this.numeroMadre,
    this.numeroPadre,
    this.retiroLecheHasta,
    this.retiroCarneHasta,
    required this.enRetiroLeche,
    required this.enRetiroCarne,
  });

  AnimalCache copyWith({
    String? condicionFisiologica,
    bool? estaPrenada,
    double? ultimoPesoKg,
    String? fechaUltimoPesaje,
    String? retiroLecheHasta,
    String? retiroCarneHasta,
    bool? enRetiroLeche,
    bool? enRetiroCarne,
  }) {
    return AnimalCache(
      idAnimal: idAnimal,
      numeroIdentificador: numeroIdentificador,
      hierro: hierro,
      nombreAlias: nombreAlias,
      sexo: sexo,
      idRaza: idRaza,
      nombreRaza: nombreRaza,
      proposito: proposito,
      condicionFisiologica: condicionFisiologica ?? this.condicionFisiologica,
      estaPrenada: estaPrenada ?? this.estaPrenada,
      ultimoPesoKg: ultimoPesoKg ?? this.ultimoPesoKg,
      fechaUltimoPesaje: fechaUltimoPesaje ?? this.fechaUltimoPesaje,
      numeroMadre: numeroMadre,
      numeroPadre: numeroPadre,
      retiroLecheHasta: retiroLecheHasta ?? this.retiroLecheHasta,
      retiroCarneHasta: retiroCarneHasta ?? this.retiroCarneHasta,
      enRetiroLeche: enRetiroLeche ?? this.enRetiroLeche,
      enRetiroCarne: enRetiroCarne ?? this.enRetiroCarne,
    );
  }

  bool get tieneRetiroActivo => enRetiroLeche || enRetiroCarne;

  bool get esCriaOLevante {
    final c = condicionFisiologica.toLowerCase();
    return c.contains('becerr') || c.contains('maut');
  }

  bool get esHembraReproductiva => sexo == 'Hembra' && !esCriaOLevante;

  bool get esToroReproductor =>
      sexo == 'Macho' && condicionFisiologica.toLowerCase().contains('toro');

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

    final numMadreRaw = json['numero_madre']?.toString();
    final numPadreRaw = json['numero_padre']?.toString();

    return AnimalCache(
      idAnimal: json['id_animal']?.toString() ?? '',
      numeroIdentificador: json['numero_identificador']?.toString() ?? '',
      hierro: json['hierro']?.toString() ?? '',
      nombreAlias: json['nombre_alias']?.toString() ?? '',
      sexo: json['sexo']?.toString() ?? 'Hembra',
      idRaza: json['id_raza']?.toString() ?? '',
      nombreRaza:
          json['nombre_raza']?.toString() ?? json['id_raza']?.toString() ?? '',
      proposito: json['proposito']?.toString() ?? 'Doble Propósito',
      condicionFisiologica: json['condicion_fisiologica']?.toString() ?? '',
      estaPrenada: json['esta_prenada'] == true || json['esta_prenada'] == 1,
      ultimoPesoKg: (json['peso_actual_kg'] as num?)?.toDouble() ??
          (json['ultimo_peso_kg'] as num?)?.toDouble() ??
          0.0,
      fechaUltimoPesaje: json['fecha_ultimo_pesaje']?.toString(),
      numeroMadre:
          (numMadreRaw != null && numMadreRaw.isNotEmpty) ? numMadreRaw : null,
      numeroPadre:
          (numPadreRaw != null && numPadreRaw.isNotEmpty) ? numPadreRaw : null,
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
        'id_raza': idRaza,
        'nombre_raza': nombreRaza,
        'proposito': proposito,
        'condicion_fisiologica': condicionFisiologica,
        'esta_prenada': estaPrenada ? 1 : 0,
        'ultimo_peso_kg': ultimoPesoKg,
        'numero_madre': numeroMadre,
        'numero_padre': numeroPadre,
        'fecha_ultimo_pesaje': fechaUltimoPesaje,
        'retiro_leche_vigente_hasta': retiroLecheHasta,
        'retiro_carne_vigente_hasta': retiroCarneHasta,
        'sincronizado_en': syncedAt,
      };
}

/// Modelo enriquecido para la Hoja de Vida Digital Individual y Genealogía.
class HojaVidaAnimal {
  final AnimalCache animal;
  final String? nombreMadre;
  final String? nombrePadre;
  final List<Map<String, dynamic>> historialOrdenos;
  final List<Map<String, dynamic>> historialPesajes;
  final List<Map<String, dynamic>> historialSanitario;
  final List<Map<String, dynamic>> historialReproductivo;
  final bool desdeServidorEnVivo;

  const HojaVidaAnimal({
    required this.animal,
    this.nombreMadre,
    this.nombrePadre,
    this.historialOrdenos = const [],
    this.historialPesajes = const [],
    this.historialSanitario = const [],
    this.historialReproductivo = const [],
    this.desdeServidorEnVivo = false,
  });

  factory HojaVidaAnimal.fromApiJson(Map<String, dynamic> json) {
    final aJson = (json['animal'] as Map<String, dynamic>?) ?? {};
    return HojaVidaAnimal(
      animal: AnimalCache.fromApiJson(aJson),
      nombreMadre: aJson['nombre_madre']?.toString(),
      nombrePadre: aJson['nombre_padre']?.toString(),
      historialOrdenos: ((json['historial_ordenos'] as List<dynamic>?) ?? [])
          .cast<Map<String, dynamic>>(),
      historialPesajes: ((json['historial_pesajes'] as List<dynamic>?) ?? [])
          .cast<Map<String, dynamic>>(),
      historialSanitario:
          ((json['historial_sanitario'] as List<dynamic>?) ?? [])
              .cast<Map<String, dynamic>>(),
      historialReproductivo:
          ((json['historial_reproductivo'] as List<dynamic>?) ?? [])
              .cast<Map<String, dynamic>>(),
      desdeServidorEnVivo: true,
    );
  }
}

/// Registro histórico de desincorporación / beneficio en canal y liberación de N° Identificador.
class VentaCanalRegistro {
  final String idVentaCanal;
  final String idAnimal;
  final String idNumeroLiberado;
  final String nombreAlias;
  final String hierro;
  final String fechaBeneficio;
  final double pesoVivoKg;
  final double rendimientoCanalPct;
  final double pesoCanalKg;
  final double precioKg;
  final double montoTotal;
  final String compradorMatadero;

  const VentaCanalRegistro({
    required this.idVentaCanal,
    required this.idAnimal,
    required this.idNumeroLiberado,
    required this.nombreAlias,
    required this.hierro,
    required this.fechaBeneficio,
    required this.pesoVivoKg,
    required this.rendimientoCanalPct,
    required this.pesoCanalKg,
    required this.precioKg,
    required this.montoTotal,
    required this.compradorMatadero,
  });

  factory VentaCanalRegistro.fromJson(Map<String, dynamic> json) {
    return VentaCanalRegistro(
      idVentaCanal: json['id_venta_canal']?.toString() ?? '',
      idAnimal: json['id_animal']?.toString() ?? '',
      idNumeroLiberado: json['id_numero_liberado']?.toString() ?? '',
      nombreAlias: json['nombre_alias']?.toString() ?? 'Ejemplar',
      hierro: json['hierro']?.toString() ?? '',
      fechaBeneficio: json['fecha_beneficio']?.toString() ?? '',
      pesoVivoKg: (json['peso_vivo_kg'] as num?)?.toDouble() ?? 0.0,
      rendimientoCanalPct:
          (json['rendimiento_canal_pct'] as num?)?.toDouble() ?? 53.0,
      pesoCanalKg: (json['peso_canal_kg'] as num?)?.toDouble() ?? 0.0,
      precioKg: (json['precio_kg'] as num?)?.toDouble() ?? 0.0,
      montoTotal: (json['monto_total'] as num?)?.toDouble() ?? 0.0,
      compradorMatadero: json['comprador_matadero']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id_venta_canal': idVentaCanal,
        'id_animal': idAnimal,
        'id_numero_liberado': idNumeroLiberado,
        'nombre_alias': nombreAlias,
        'hierro': hierro,
        'fecha_beneficio': fechaBeneficio,
        'peso_vivo_kg': pesoVivoKg,
        'rendimiento_canal_pct': rendimientoCanalPct,
        'peso_canal_kg': pesoCanalKg,
        'precio_kg': precioKg,
        'monto_total': montoTotal,
        'comprador_matadero': compradorMatadero,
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

  factory ResumenEjecutivoAdmin.desdeEstadoLocal({
    required ConfiguracionFinca cfg,
    required List<AnimalCache> padron,
    double litrosOrdenadosColaHoy = 0.0,
    int ventasCanalLocalCount = 0,
    double ingresosCanalPendientesUsd = 0.0,
    ResumenEjecutivoAdmin? previoCacheado,
  }) {
    final alertas = <AlertaPrioritaria>[];
    for (final a in padron) {
      if (a.tieneRetiroActivo) {
        alertas.add(
          AlertaPrioritaria(
            titulo:
                'Animal #${a.numeroIdentificador} (${a.nombreAlias}) • En Retiro',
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
    final baseCanal = previoCacheado?.beneficiadosEnCanal ?? 0;
    final totalCanal = ventasCanalLocalCount > baseCanal
        ? ventasCanalLocalCount
        : baseCanal;

    return ResumenEjecutivoAdmin(
      lecheEnTanqueLitros: baseTanque + litrosOrdenadosColaHoy,
      capacidadTanqueLitros: cfg.capacidadTanqueLitros,
      ordenadoHoyLitros: baseHoy + litrosOrdenadosColaHoy,
      rebanoActivoTotal: padron.length,
      hembrasPrenadas: padron.where((a) => a.estaPrenada).length,
      beneficiadosEnCanal: totalCanal,
      animalesEnRetiroSanitario:
          padron.where((a) => a.tieneRetiroActivo).length,
      utilidadEnCajaUsd:
          (previoCacheado?.utilidadEnCajaUsd ?? 0.0) + ingresosCanalPendientesUsd,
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
    if (guardadas.isEmpty) {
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
    } else {
      for (final g in guardadas) {
        listaAlertas.add(
          AlertaPrioritaria.fromJson(g as Map<String, dynamic>),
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

// --- Modelos del Sprint 3: Sanidad (Módulo 4) y Producción Leche/Carne (Módulo 3) ---

class ProductoVademecum {
  final String etiquetaChip;
  final String tipoEvento;
  final String nombreProducto;
  final int diasRetiroLeche;
  final int diasRetiroCarne;

  const ProductoVademecum({
    required this.etiquetaChip,
    required this.tipoEvento,
    required this.nombreProducto,
    required this.diasRetiroLeche,
    required this.diasRetiroCarne,
  });

  static const List<ProductoVademecum> catalogoReferencia = [
    ProductoVademecum(
      etiquetaChip: '💉 Fiebre Aftosa (INSAI)',
      tipoEvento: 'Vacunación Oficial (INSAI)',
      nombreProducto: 'Vacuna Fiebre Aftosa',
      diasRetiroLeche: 0,
      diasRetiroCarne: 0,
    ),
    ProductoVademecum(
      etiquetaChip: '💉 Rabia (INSAI)',
      tipoEvento: 'Vacunación Oficial (INSAI)',
      nombreProducto: 'Vacuna Antirrábica Bovina',
      diasRetiroLeche: 0,
      diasRetiroCarne: 0,
    ),
    ProductoVademecum(
      etiquetaChip: '💉 Brucelosis RB51',
      tipoEvento: 'Vacunación Oficial (INSAI)',
      nombreProducto: 'Brucelosis Cepa RB51',
      diasRetiroLeche: 0,
      diasRetiroCarne: 0,
    ),
    ProductoVademecum(
      etiquetaChip: '🧪 Prueba Brucelosis/TBC',
      tipoEvento: 'Prueba Diagnóstica',
      nombreProducto: 'Serología Brucelosis / Tuberculina',
      diasRetiroLeche: 0,
      diasRetiroCarne: 0,
    ),
    ProductoVademecum(
      etiquetaChip: '💊 Oxitetraciclina L.A.',
      tipoEvento: 'Antibiótico',
      nombreProducto: 'Oxitetraciclina 20% L.A.',
      diasRetiroLeche: 7,
      diasRetiroCarne: 28,
    ),
    ProductoVademecum(
      etiquetaChip: '💊 Penicilina / Estrepto.',
      tipoEvento: 'Antibiótico',
      nombreProducto: 'Penicilina + Estreptomicina',
      diasRetiroLeche: 4,
      diasRetiroCarne: 21,
    ),
    ProductoVademecum(
      etiquetaChip: '🐛 Ivermectina 1%',
      tipoEvento: 'Desparasitación',
      nombreProducto: 'Ivermectina 1%',
      diasRetiroLeche: 35,
      diasRetiroCarne: 35,
    ),
    ProductoVademecum(
      etiquetaChip: '🐛 Albendazol',
      tipoEvento: 'Desparasitación',
      nombreProducto: 'Albendazol Oral / Iny.',
      diasRetiroLeche: 3,
      diasRetiroCarne: 14,
    ),
    ProductoVademecum(
      etiquetaChip: '🩹 Flunixin Meglumine',
      tipoEvento: 'Antiinflamatorio',
      nombreProducto: 'Flunixin Meglumine',
      diasRetiroLeche: 2,
      diasRetiroCarne: 7,
    ),
  ];
}

class EventoSanitarioItem {
  final String idEventoSanitario;
  final String numeroIdentificador;
  final String nombreAlias;
  final String tipoEvento;
  final String productoUsado;
  final int diasRetiroLeche;
  final int diasRetiroCarne;
  final String fechaAplicacion;
  final String fechaFinRetiroLeche;
  final String fechaFinRetiroCarne;
  final String? dosisVia;
  final String? responsableSanitario;
  final bool pendienteSync;

  const EventoSanitarioItem({
    required this.idEventoSanitario,
    required this.numeroIdentificador,
    required this.nombreAlias,
    required this.tipoEvento,
    required this.productoUsado,
    required this.diasRetiroLeche,
    required this.diasRetiroCarne,
    required this.fechaAplicacion,
    required this.fechaFinRetiroLeche,
    required this.fechaFinRetiroCarne,
    this.dosisVia,
    this.responsableSanitario,
    this.pendienteSync = false,
  });

  bool get tieneRetiroVigenteHoy {
    final hoy = DateTime.now().toIso8601String().substring(0, 10);
    final actLeche = diasRetiroLeche > 0 && fechaFinRetiroLeche.compareTo(hoy) >= 0;
    final actCarne = diasRetiroCarne > 0 && fechaFinRetiroCarne.compareTo(hoy) >= 0;
    return actLeche || actCarne;
  }

  factory EventoSanitarioItem.fromJson(Map<String, dynamic> json) {
    return EventoSanitarioItem(
      idEventoSanitario: json['id_evento_sanitario']?.toString() ?? '',
      numeroIdentificador: json['numero_identificador']?.toString() ?? '',
      nombreAlias: json['nombre_alias']?.toString() ?? '',
      tipoEvento: json['tipo_evento']?.toString() ?? 'Tratamiento',
      productoUsado: json['producto_usado']?.toString() ?? '',
      diasRetiroLeche: (json['dias_retiro_leche'] as num?)?.toInt() ?? 0,
      diasRetiroCarne: (json['dias_retiro_carne'] as num?)?.toInt() ?? 0,
      fechaAplicacion: json['fecha_aplicacion']?.toString() ?? '',
      fechaFinRetiroLeche: json['fecha_fin_retiro_leche']?.toString() ?? '',
      fechaFinRetiroCarne: json['fecha_fin_retiro_carne']?.toString() ?? '',
      dosisVia: json['dosis_via']?.toString(),
      responsableSanitario: json['responsable_sanitario']?.toString(),
      pendienteSync: json['pendiente_sync'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id_evento_sanitario': idEventoSanitario,
        'numero_identificador': numeroIdentificador,
        'nombre_alias': nombreAlias,
        'tipo_evento': tipoEvento,
        'producto_usado': productoUsado,
        'dias_retiro_leche': diasRetiroLeche,
        'dias_retiro_carne': diasRetiroCarne,
        'fecha_aplicacion': fechaAplicacion,
        'fecha_fin_retiro_leche': fechaFinRetiroLeche,
        'fecha_fin_retiro_carne': fechaFinRetiroCarne,
        'dosis_via': dosisVia,
        'responsable_sanitario': responsableSanitario,
        'pendiente_sync': pendienteSync,
      };
}

class RegistroOrdenoItem {
  final String idOrdeno;
  final String numeroIdentificador;
  final String nombreAlias;
  final String fechaHora;
  final String jornada;
  final double cantidadLitros;
  final bool esDescarte;
  final String? nombreUsuario;
  final bool pendienteSync;

  const RegistroOrdenoItem({
    required this.idOrdeno,
    required this.numeroIdentificador,
    required this.nombreAlias,
    required this.fechaHora,
    required this.jornada,
    required this.cantidadLitros,
    required this.esDescarte,
    this.nombreUsuario,
    this.pendienteSync = false,
  });

  factory RegistroOrdenoItem.fromJson(Map<String, dynamic> json) {
    return RegistroOrdenoItem(
      idOrdeno: json['id_ordeno']?.toString() ?? '',
      numeroIdentificador: json['numero_identificador']?.toString() ?? '',
      nombreAlias: json['nombre_alias']?.toString() ?? '',
      fechaHora: json['fecha_hora']?.toString() ?? '',
      jornada: json['jornada']?.toString() ?? 'Mañana',
      cantidadLitros: (json['cantidad_litros'] as num?)?.toDouble() ?? 0.0,
      esDescarte: json['es_descarte'] == true || json['es_descarte'] == 1,
      nombreUsuario: json['nombre_usuario']?.toString(),
      pendienteSync: json['pendiente_sync'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id_ordeno': idOrdeno,
        'numero_identificador': numeroIdentificador,
        'nombre_alias': nombreAlias,
        'fecha_hora': fechaHora,
        'jornada': jornada,
        'cantidad_litros': cantidadLitros,
        'es_descarte': esDescarte,
        'nombre_usuario': nombreUsuario,
        'pendiente_sync': pendienteSync,
      };
}

class VentaLecheRegistro {
  final String idVentaLeche;
  final String fechaDespacho;
  final double litrosVendidos;
  final double precioUnitarioLitro;
  final double montoTotal;
  final String compradorDestino;
  final bool pendienteSync;

  const VentaLecheRegistro({
    required this.idVentaLeche,
    required this.fechaDespacho,
    required this.litrosVendidos,
    required this.precioUnitarioLitro,
    required this.montoTotal,
    required this.compradorDestino,
    this.pendienteSync = false,
  });

  factory VentaLecheRegistro.fromJson(Map<String, dynamic> json) {
    return VentaLecheRegistro(
      idVentaLeche: json['id_venta_leche']?.toString() ?? '',
      fechaDespacho: json['fecha_despacho']?.toString() ?? '',
      litrosVendidos: (json['litros_vendidos'] as num?)?.toDouble() ?? 0.0,
      precioUnitarioLitro:
          (json['precio_unitario_litro'] as num?)?.toDouble() ?? 0.0,
      montoTotal: (json['monto_total'] as num?)?.toDouble() ?? 0.0,
      compradorDestino: json['comprador_destino']?.toString() ?? '',
      pendienteSync: json['pendiente_sync'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id_venta_leche': idVentaLeche,
        'fecha_despacho': fechaDespacho,
        'litros_vendidos': litrosVendidos,
        'precio_unitario_litro': precioUnitarioLitro,
        'monto_total': montoTotal,
        'comprador_destino': compradorDestino,
        'pendiente_sync': pendienteSync,
      };
}

class RegistroPesajeItem {
  final String idPesaje;
  final String numeroIdentificador;
  final String nombreAlias;
  final String condicionFisiologica;
  final String fechaPesaje;
  final double pesoKg;
  final double pesoPrevioKg;
  final int diasTranscurridos;
  final double gdpKgDia;
  final String desempeno;
  final bool pendienteSync;

  const RegistroPesajeItem({
    required this.idPesaje,
    required this.numeroIdentificador,
    required this.nombreAlias,
    required this.condicionFisiologica,
    required this.fechaPesaje,
    required this.pesoKg,
    required this.pesoPrevioKg,
    required this.diasTranscurridos,
    required this.gdpKgDia,
    required this.desempeno,
    this.pendienteSync = false,
  });

  /// Calcula (dias, gdpKgDia, desempeno, sugerenciaTransicion)
  static (int, double, String, String?) calcularMetricasGdp({
    required double pesoActualKg,
    required double pesoPrevioKg,
    String? fechaUltimoPesajeIso,
    required String fechaNuevaIso,
    required String condicionActual,
  }) {
    int dias = 30;
    if (fechaUltimoPesajeIso != null && fechaUltimoPesajeIso.length >= 10) {
      final prev = DateTime.tryParse(fechaUltimoPesajeIso.substring(0, 10));
      final curr = DateTime.tryParse(fechaNuevaIso.substring(0, 10));
      if (prev != null && curr != null) {
        final diff = curr.difference(prev).inDays;
        dias = diff > 0 ? diff : 1;
      }
    }

    double gdp =
        double.parse(((pesoActualKg - pesoPrevioKg) / dias).toStringAsFixed(3));
    String desempeno;
    if (fechaUltimoPesajeIso == null &&
        (pesoActualKg - pesoPrevioKg).abs() < 0.01) {
      gdp = 0.0;
      desempeno = 'Inicial';
    } else if (gdp >= 0.60) {
      desempeno = 'Excelente';
    } else if (gdp >= 0.30) {
      desempeno = 'Normal';
    } else {
      desempeno = 'Estancado';
    }

    String? sugerencia;
    final cLow = condicionActual.toLowerCase();
    if (cLow.contains('becerr') && pesoActualKg >= 180) {
      sugerencia =
          'Umbral de destete alcanzado (≥ 180 kg): evaluar paso a Maute/Mauta.';
    } else if (cLow.contains('maut') && pesoActualKg >= 350) {
      sugerencia =
          'Umbral de levante alcanzado (≥ 350 kg): evaluar paso a Novillo/Novilla.';
    }

    return (dias, gdp, desempeno, sugerencia);
  }

  factory RegistroPesajeItem.fromJson(Map<String, dynamic> json) {
    return RegistroPesajeItem(
      idPesaje: json['id_pesaje']?.toString() ?? '',
      numeroIdentificador: json['numero_identificador']?.toString() ?? '',
      nombreAlias: json['nombre_alias']?.toString() ?? '',
      condicionFisiologica: json['condicion_fisiologica']?.toString() ?? '',
      fechaPesaje: json['fecha_pesaje']?.toString() ?? '',
      pesoKg: (json['peso_kg'] as num?)?.toDouble() ?? 0.0,
      pesoPrevioKg: (json['peso_previo_kg'] as num?)?.toDouble() ?? 0.0,
      diasTranscurridos: (json['dias_transcurridos'] as num?)?.toInt() ?? 30,
      gdpKgDia: (json['gdp_kg_dia'] as num?)?.toDouble() ?? 0.0,
      desempeno: json['desempeno']?.toString() ?? 'Normal',
      pendienteSync: json['pendiente_sync'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id_pesaje': idPesaje,
        'numero_identificador': numeroIdentificador,
        'nombre_alias': nombreAlias,
        'condicion_fisiologica': condicionFisiologica,
        'fecha_pesaje': fechaPesaje,
        'peso_kg': pesoKg,
        'peso_previo_kg': pesoPrevioKg,
        'dias_transcurridos': diasTranscurridos,
        'gdp_kg_dia': gdpKgDia,
        'desempeno': desempeno,
        'pendiente_sync': pendienteSync,
      };
}

/// Datos de alta automática de cría durante el registro de un Parto (Online u Offline).
class DatosCriaDraft {
  final String? idAnimal;
  final String numeroIdentificador;
  final String hierro;
  final String nombreAlias;
  final String sexo; // 'Hembra' | 'Macho'
  final String idRaza;
  final String nombreRaza;
  final double pesoNacerKg;

  const DatosCriaDraft({
    this.idAnimal,
    required this.numeroIdentificador,
    required this.hierro,
    required this.nombreAlias,
    required this.sexo,
    required this.idRaza,
    required this.nombreRaza,
    required this.pesoNacerKg,
  });

  Map<String, dynamic> toApiPayload({String? idGenerado}) => {
        'id_animal': idGenerado ?? idAnimal,
        'numero_identificador': numeroIdentificador.trim().replaceAll('#', ''),
        'hierro': hierro.trim(),
        'nombre_alias': nombreAlias.trim(),
        'sexo': sexo,
        'id_raza': idRaza,
        'peso_nacer_kg': pesoNacerKg,
      };
}

/// Evento del Módulo 5: Gestión Reproductiva, Secado y Partos con Alta Automática de Cría.
class EventoReproductivoItem {
  static const List<String> tiposEvento = [
    'Inseminación / Monta',
    'Diagnóstico Preñez',
    'Secado',
    'Parto',
    'Celo',
    'Aborto',
  ];

  final String idEventoReproductivo;
  final String numeroHembra;
  final String nombreHembra;
  final String tipoEvento;
  final String? numeroMacho;
  final String? nombreMacho;
  final String fechaEvento;
  final String resultado;
  final String? fechaEstimadaParto;
  final String? fechaAlertaSecado;
  final String? numeroCria;
  final String? observaciones;
  final String? nombreUsuario;
  final bool pendienteSync;

  const EventoReproductivoItem({
    required this.idEventoReproductivo,
    required this.numeroHembra,
    required this.nombreHembra,
    required this.tipoEvento,
    this.numeroMacho,
    this.nombreMacho,
    required this.fechaEvento,
    required this.resultado,
    this.fechaEstimadaParto,
    this.fechaAlertaSecado,
    this.numeroCria,
    this.observaciones,
    this.nombreUsuario,
    this.pendienteSync = false,
  });

  /// Calcula (fechaPartoIso, fechaSecadoIso, fechaMaternidadIso) según parámetros de finca.
  static (String, String, String) proyectarFechasGestacion({
    required String fechaServicioIso,
    int diasGestacionRef = 283,
    int diasAlertaSecado = 60,
  }) {
    final base = DateTime.tryParse(
          fechaServicioIso.length >= 10
              ? fechaServicioIso.substring(0, 10)
              : fechaServicioIso,
        ) ??
        DateTime.now();
    final fParto = base.add(Duration(days: diasGestacionRef));
    final fSecado = fParto.subtract(Duration(days: diasAlertaSecado));
    final fMaternidad = fParto.subtract(const Duration(days: 15));
    return (
      fParto.toIso8601String().substring(0, 10),
      fSecado.toIso8601String().substring(0, 10),
      fMaternidad.toIso8601String().substring(0, 10),
    );
  }

  /// Detecta riesgo de endogamia / consanguinidad usando exclusivamente N° Identificador genealógico.
  static String? detectarRiesgoEndogamia(
    AnimalCache hembra,
    AnimalCache macho,
  ) {
    final hNum = hembra.numeroIdentificador.trim();
    final mNum = macho.numeroIdentificador.trim();
    final hPadre = hembra.numeroPadre?.trim();
    final hMadre = hembra.numeroMadre?.trim();
    final mPadre = macho.numeroPadre?.trim();
    final mMadre = macho.numeroMadre?.trim();

    if (hPadre != null && hPadre.isNotEmpty && hPadre == mNum) {
      return 'Endogamia directa padre-hija: #${macho.numeroIdentificador} (${macho.nombreAlias}) figura como PADRE de #${hembra.numeroIdentificador}.';
    }
    if (mMadre != null && mMadre.isNotEmpty && mMadre == hNum) {
      return 'Endogamia directa madre-hijo: #${hembra.numeroIdentificador} (${hembra.nombreAlias}) figura como MADRE del toro #${macho.numeroIdentificador}.';
    }
    if (hPadre != null &&
        hPadre.isNotEmpty &&
        mPadre != null &&
        mPadre.isNotEmpty &&
        hPadre == mPadre) {
      return 'Alerta de consanguinidad: ambos ejemplares comparten el mismo Padre (#$hPadre).';
    }
    if (hMadre != null &&
        hMadre.isNotEmpty &&
        mMadre != null &&
        mMadre.isNotEmpty &&
        hMadre == mMadre) {
      return 'Alerta de consanguinidad: ambos ejemplares comparten la misma Madre (#$hMadre).';
    }
    return null;
  }

  factory EventoReproductivoItem.fromJson(Map<String, dynamic> json) {
    final rawMacho = json['numero_macho']?.toString();
    final rawCria = json['numero_cria']?.toString();
    final rawParto = json['fecha_estimada_parto']?.toString();
    final rawSecado = json['fecha_alerta_secado']?.toString();
    return EventoReproductivoItem(
      idEventoReproductivo:
          json['id_evento_reproductivo']?.toString() ?? '',
      numeroHembra: json['numero_hembra']?.toString() ?? '',
      nombreHembra: json['nombre_hembra']?.toString() ?? 'Hembra',
      tipoEvento: json['tipo_evento']?.toString() ?? '',
      numeroMacho:
          (rawMacho != null && rawMacho.isNotEmpty) ? rawMacho : null,
      nombreMacho: json['nombre_macho']?.toString(),
      fechaEvento: json['fecha_evento']?.toString() ?? '',
      resultado: json['resultado']?.toString() ?? '',
      fechaEstimadaParto:
          (rawParto != null && rawParto.isNotEmpty) ? rawParto : null,
      fechaAlertaSecado:
          (rawSecado != null && rawSecado.isNotEmpty) ? rawSecado : null,
      numeroCria: (rawCria != null && rawCria.isNotEmpty) ? rawCria : null,
      observaciones: json['observaciones']?.toString(),
      nombreUsuario: json['nombre_usuario']?.toString(),
      pendienteSync: json['pendiente_sync'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id_evento_reproductivo': idEventoReproductivo,
        'numero_hembra': numeroHembra,
        'nombre_hembra': nombreHembra,
        'tipo_evento': tipoEvento,
        'numero_macho': numeroMacho,
        'nombre_macho': nombreMacho,
        'fecha_evento': fechaEvento,
        'resultado': resultado,
        'fecha_estimada_parto': fechaEstimadaParto,
        'fecha_alerta_secado': fechaAlertaSecado,
        'numero_cria': numeroCria,
        'observaciones': observaciones,
        'nombre_usuario': nombreUsuario,
        'pendiente_sync': pendienteSync,
      };
}

/// Asiento del Módulo 6: Control Financiero Operativo y Costos Directos (Solo Admin).
class TransaccionFinancieraItem {
  static const List<String> categoriasIngreso = [
    'Venta de Leche',
    'Venta de Ganado / Canal',
    'Subproductos',
    'Otros Ingresos',
  ];

  static const List<String> categoriasEgreso = [
    'Alimentación y Suplementos',
    'Sanidad y Medicamentos',
    'Mano de Obra Operativa',
    'Mantenimiento de Finca',
    'Otros Egresos',
  ];

  final String idTransaccion;
  final String tipoMovimiento; // 'Ingreso' | 'Egreso'
  final String categoria;
  final double monto;
  final String fechaTransaccion;
  final String descripcion;
  final String? nombreUsuario;
  final bool pendienteSync;

  const TransaccionFinancieraItem({
    required this.idTransaccion,
    required this.tipoMovimiento,
    required this.categoria,
    required this.monto,
    required this.fechaTransaccion,
    required this.descripcion,
    this.nombreUsuario,
    this.pendienteSync = false,
  });

  bool get esIngreso => tipoMovimiento == 'Ingreso';

  factory TransaccionFinancieraItem.fromJson(Map<String, dynamic> json) {
    return TransaccionFinancieraItem(
      idTransaccion: json['id_transaccion']?.toString() ?? '',
      tipoMovimiento: json['tipo_movimiento']?.toString() ?? 'Egreso',
      categoria: json['categoria']?.toString() ?? 'Otros Egresos',
      monto: (json['monto'] as num?)?.toDouble() ?? 0.0,
      fechaTransaccion: json['fecha_transaccion']?.toString() ?? '',
      descripcion: json['descripcion']?.toString() ?? '',
      nombreUsuario: json['nombre_usuario']?.toString(),
      pendienteSync: json['pendiente_sync'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id_transaccion': idTransaccion,
        'tipo_movimiento': tipoMovimiento,
        'categoria': categoria,
        'monto': monto,
        'fecha_transaccion': fechaTransaccion,
        'descripcion': descripcion,
        'nombre_usuario': nombreUsuario,
        'pendiente_sync': pendienteSync,
      };
}

/// KPIs de Rentabilidad, Flujo de Caja y Costo Directo por Litro ($/L).
class ResumenFinancieroKpis {
  final double totalIngresos;
  final double totalEgresos;
  final double utilidadNeta;
  final double margenOperativoPct;
  final double totalLitrosProducidos;
  final double costoDirectoPorLitro;

  const ResumenFinancieroKpis({
    required this.totalIngresos,
    required this.totalEgresos,
    required this.utilidadNeta,
    required this.margenOperativoPct,
    required this.totalLitrosProducidos,
    required this.costoDirectoPorLitro,
  });

  factory ResumenFinancieroKpis.calcular({
    required List<TransaccionFinancieraItem> transacciones,
    required double totalLitrosProducidos,
  }) {
    double ing = 0.0;
    double egr = 0.0;
    for (final t in transacciones) {
      if (t.esIngreso) {
        ing += t.monto;
      } else {
        egr += t.monto;
      }
    }
    ing = double.parse(ing.toStringAsFixed(2));
    egr = double.parse(egr.toStringAsFixed(2));
    final util = double.parse((ing - egr).toStringAsFixed(2));
    final margen = ing > 0
        ? double.parse(((util / ing) * 100.0).toStringAsFixed(1))
        : 0.0;
    final litros = double.parse(totalLitrosProducidos.toStringAsFixed(2));
    final costoLitro = litros > 0
        ? double.parse((egr / litros).toStringAsFixed(3))
        : 0.0;

    return ResumenFinancieroKpis(
      totalIngresos: ing,
      totalEgresos: egr,
      utilidadNeta: util,
      margenOperativoPct: margen,
      totalLitrosProducidos: litros,
      costoDirectoPorLitro: costoLitro,
    );
  }

  factory ResumenFinancieroKpis.fromApiJson(Map<String, dynamic> json) {
    final ing = (json['total_ingresos'] as num?)?.toDouble() ?? 0.0;
    final egr = (json['total_egresos'] as num?)?.toDouble() ?? 0.0;
    final util = (json['utilidad_neta'] as num?)?.toDouble() ?? (ing - egr);
    final margen = ing > 0
        ? double.parse(((util / ing) * 100.0).toStringAsFixed(1))
        : 0.0;
    return ResumenFinancieroKpis(
      totalIngresos: ing,
      totalEgresos: egr,
      utilidadNeta: util,
      margenOperativoPct: margen,
      totalLitrosProducidos:
          (json['total_litros_producidos'] as num?)?.toDouble() ?? 0.0,
      costoDirectoPorLitro:
          (json['costo_directo_por_litro'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => {
        'total_ingresos': totalIngresos,
        'total_egresos': totalEgresos,
        'utilidad_neta': utilidadNeta,
        'margen_operativo_pct': margenOperativoPct,
        'total_litros_producidos': totalLitrosProducidos,
        'costo_directo_por_litro': costoDirectoPorLitro,
      };
}

/// Evento del Módulo 7: Bitácora Inmutable de Auditoría (Solo lectura / Append-Only).
class RegistroAuditoriaItem {
  final String idEventoAuditoria;
  final String nombreUsuario;
  final String identificadorAcceso;
  final String rolMomento; // 'ADMINISTRADOR' | 'OPERADOR'
  final String modulo;
  final String tipoAccion;
  final String entidadAfectada;
  final String origenConectividad; // 'ONLINE_DIRECTO' | 'OFFLINE_SINCRONIZADO' | 'LOCAL_PENDIENTE'
  final int fechaHoraServidorMs;
  final String resumenDatos;

  const RegistroAuditoriaItem({
    required this.idEventoAuditoria,
    required this.nombreUsuario,
    required this.identificadorAcceso,
    required this.rolMomento,
    required this.modulo,
    required this.tipoAccion,
    required this.entidadAfectada,
    required this.origenConectividad,
    required this.fechaHoraServidorMs,
    required this.resumenDatos,
  });

  String get fechaHoraLegible {
    final dt = DateTime.fromMillisecondsSinceEpoch(fechaHoraServidorMs);
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  factory RegistroAuditoriaItem.fromJson(Map<String, dynamic> json) {
    final datos = json['datos'];
    String resumen = json['resumen_datos']?.toString() ?? '';
    if (resumen.isEmpty && datos is Map<String, dynamic> && datos.isNotEmpty) {
      resumen = datos.entries
          .where((e) => e.value != null && e.value.toString().isNotEmpty)
          .take(4)
          .map((e) => '${e.key}: ${e.value}')
          .join(' • ');
    }
    return RegistroAuditoriaItem(
      idEventoAuditoria: json['id_historial']?.toString() ??
          json['id_evento_auditoria']?.toString() ??
          '',
      nombreUsuario: json['nombre_usuario']?.toString() ?? 'Usuario',
      identificadorAcceso: json['identificador_acceso']?.toString() ?? '',
      rolMomento: json['rol_momento']?.toString() ?? 'OPERADOR',
      modulo: json['modulo']?.toString() ?? 'General',
      tipoAccion: json['tipo_accion']?.toString() ?? 'Acción',
      entidadAfectada: json['entidad_afectada']?.toString() ?? '',
      origenConectividad:
          json['origen_conectividad']?.toString() ?? 'ONLINE_DIRECTO',
      fechaHoraServidorMs:
          (json['fecha_hora_servidor'] as num?)?.toInt() ??
              DateTime.now().millisecondsSinceEpoch,
      resumenDatos: resumen,
    );
  }

  Map<String, dynamic> toJson() => {
        'id_evento_auditoria': idEventoAuditoria,
        'nombre_usuario': nombreUsuario,
        'identificador_acceso': identificadorAcceso,
        'rol_momento': rolMomento,
        'modulo': modulo,
        'tipo_accion': tipoAccion,
        'entidad_afectada': entidadAfectada,
        'origen_conectividad': origenConectividad,
        'fecha_hora_servidor': fechaHoraServidorMs,
        'resumen_datos': resumenDatos,
      };
}
