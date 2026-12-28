import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../domain/models/app_models.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiService {
  static const String productionServerUrl = 'https://fincacontrol.onrender.com';

  String _baseUrl;
  String? _jwtToken;
  String? _refreshToken;
  final http.Client _client;

  ApiService({String? initialBaseUrl, http.Client? client})
      : _baseUrl = initialBaseUrl ?? defaultServerUrl(),
        _client = client ?? http.Client();

  static String defaultServerUrl() => productionServerUrl;

  String get baseUrl => _baseUrl;
  String? get jwtToken => _jwtToken;
  String? get refreshToken => _refreshToken;

  void setBaseUrl(String url) {
    var clean = url.trim();
    if (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (clean.isNotEmpty) {
      _baseUrl = clean;
    }
  }

  void setToken(String? token, {String? refreshToken}) {
    _jwtToken = token;
    if (refreshToken != null) {
      _refreshToken = refreshToken;
    }
  }

  void clearTokens() {
    _jwtToken = null;
    _refreshToken = null;
  }

  Map<String, String> _headers({bool auth = true}) {
    final h = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };
    if (auth && _jwtToken != null && _jwtToken!.isNotEmpty) {
      h['Authorization'] = 'Bearer $_jwtToken';
    }
    return h;
  }

  Map<String, dynamic> _decodeResponse(http.Response res) {
    Map<String, dynamic> body = {};
    if (res.bodyBytes.isNotEmpty) {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        body = decoded;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return body;
    }
    final detail = body['detail']?.toString() ??
        'Error HTTP ${res.statusCode} al conectar con el servidor.';
    throw ApiException(detail, statusCode: res.statusCode);
  }

  Future<bool> verificarSaludServidor({
    Duration timeout = const Duration(seconds: 6),
  }) async {
    try {
      final res = await _client
          .get(
            Uri.parse('$_baseUrl/api/v1/health'),
            headers: _headers(auth: false),
          )
          .timeout(timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<(bool, String)> verificarDisponibilidadUsuario(String login) async {
    final clean = login.trim().toLowerCase().replaceAll(' ', '');
    if (clean.length < 3) {
      return (false, 'El nombre de usuario debe tener al menos 3 caracteres.');
    }
    final uri = Uri.parse('$_baseUrl/api/v1/auth/disponible')
        .replace(queryParameters: {'login': clean});
    final res = await _client
        .get(uri, headers: _headers(auth: false))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 404) {
      return (
        false,
        'El servidor en la nube aún no tiene activa la verificación de usuarios. Sube los cambios del backend a GitHub/Render y reintenta.',
      );
    }
    final data = _decodeResponse(res);
    final disp = data['disponible'] == true;
    final msg = data['mensaje']?.toString() ??
        (disp
            ? 'Usuario disponible.'
            : 'Ese nombre de usuario ya está en uso.');
    return (disp, msg);
  }

  Future<(String, String?, UsuarioSistema, ConfiguracionFinca)>
      bootstrapInicial({
    String? idUsuario,
    required String nombreCompleto,
    String? cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String credencial,
    required ConfiguracionFinca configuracion,
    String origenConectividad = 'ONLINE_DIRECTO',
    int? fechaHoraCampo,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/auth/bootstrap-inicial'),
          headers: _headers(auth: false),
          body: jsonEncode({
            'id_usuario': idUsuario,
            'nombre_completo': nombreCompleto.trim(),
            'cedula_telefono': cedulaTelefono?.trim(),
            'cargo_finca': cargoFinca.trim(),
            'identificador_acceso': identificadorAcceso.trim(),
            'credencial': credencial.trim(),
            'configuracion': configuracion.toJson(),
            'origen_conectividad': origenConectividad,
            'fecha_hora_campo': fechaHoraCampo,
          }),
        )
        .timeout(const Duration(seconds: 15));

    final data = _decodeResponse(res);
    final token = data['token']?.toString() ?? '';
    final refresh = data['refresh_token']?.toString();
    final user =
        UsuarioSistema.fromJson(data['usuario'] as Map<String, dynamic>);
    final cfg = ConfiguracionFinca.fromJson(
      (data['configuracion'] as Map<String, dynamic>?) ?? configuracion.toJson(),
    );
    _jwtToken = token;
    _refreshToken = refresh;
    return (token, refresh, user, cfg);
  }

  Future<(String, String?, UsuarioSistema)> login({
    required String identificadorAcceso,
    required String credencial,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/auth/login'),
          headers: _headers(auth: false),
          body: jsonEncode({
            'identificador_acceso': identificadorAcceso.trim(),
            'credencial': credencial.trim(),
          }),
        )
        .timeout(const Duration(seconds: 15));

    final data = _decodeResponse(res);
    final token = data['token']?.toString() ?? '';
    final refresh = data['refresh_token']?.toString();
    final user =
        UsuarioSistema.fromJson(data['usuario'] as Map<String, dynamic>);
    _jwtToken = token;
    _refreshToken = refresh;
    return (token, refresh, user);
  }

  Future<(String, String?, UsuarioSistema)> renovarSesionConRefreshToken(
    String refreshToken,
  ) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/auth/refresh'),
          headers: _headers(auth: false),
          body: jsonEncode({'refresh_token': refreshToken.trim()}),
        )
        .timeout(const Duration(seconds: 12));

    final data = _decodeResponse(res);
    final token = data['token']?.toString() ?? '';
    final newRefresh = data['refresh_token']?.toString() ?? refreshToken;
    final user =
        UsuarioSistema.fromJson(data['usuario'] as Map<String, dynamic>);
    _jwtToken = token;
    _refreshToken = newRefresh;
    return (token, newRefresh, user);
  }

  Future<ResumenEjecutivoAdmin> obtenerResumenRapidoAdmin() async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/v1/admin/resumen-rapido'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 8));
    return ResumenEjecutivoAdmin.fromApiJson(_decodeResponse(res));
  }

  Future<List<UsuarioSistema>> listarUsuarios() async {
    final res = await _client
        .get(Uri.parse('$_baseUrl/api/v1/usuarios'), headers: _headers())
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['usuarios'] as List<dynamic>?) ?? [];
    return list
        .map((e) => UsuarioSistema.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> crearUsuario({
    String? idUsuario,
    required String nombreCompleto,
    required String cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String credencial,
    required RolUsuario rol,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/usuarios'),
          headers: _headers(),
          body: jsonEncode({
            'id_usuario': idUsuario,
            'nombre_completo': nombreCompleto,
            'cedula_telefono': cedulaTelefono,
            'cargo_finca': cargoFinca,
            'identificador_acceso': identificadorAcceso,
            'credencial': credencial,
            'rol': rol.apiValue,
          }),
        )
        .timeout(const Duration(seconds: 8));
    _decodeResponse(res);
  }

  Future<void> cambiarPinUsuario({
    required String idUsuario,
    required String nuevoPin,
  }) async {
    final res = await _client
        .put(
          Uri.parse('$_baseUrl/api/v1/usuarios/$idUsuario'),
          headers: _headers(),
          body: jsonEncode({'nueva_credencial': nuevoPin}),
        )
        .timeout(const Duration(seconds: 8));
    _decodeResponse(res);
  }

  Future<void> cambiarEstadoUsuario({
    required String idUsuario,
    required bool activo,
  }) async {
    final res = await _client
        .patch(
          Uri.parse('$_baseUrl/api/v1/usuarios/$idUsuario/estado'),
          headers: _headers(),
          body: jsonEncode({'activo': activo}),
        )
        .timeout(const Duration(seconds: 8));
    _decodeResponse(res);
  }

  Future<(ConfiguracionFinca, double)> obtenerConfiguracion() async {
    final res = await _client
        .get(Uri.parse('$_baseUrl/api/v1/configuracion'), headers: _headers())
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final cfg = ConfiguracionFinca.fromJson(
      (data['configuracion'] as Map<String, dynamic>?) ?? {},
    );
    final tanque = (data['tanque'] as Map<String, dynamic>?) ?? {};
    final disp = (tanque['litros_disponibles'] as num?)?.toDouble() ?? 0.0;
    return (cfg, disp);
  }

  Future<void> guardarConfiguracion(ConfiguracionFinca cfg) async {
    final res = await _client
        .put(
          Uri.parse('$_baseUrl/api/v1/configuracion'),
          headers: _headers(),
          body: jsonEncode(cfg.toJson()),
        )
        .timeout(const Duration(seconds: 8));
    _decodeResponse(res);
  }

  Future<List<RazaBovina>> listarRazas() async {
    final res = await _client
        .get(Uri.parse('$_baseUrl/api/v1/razas'), headers: _headers())
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['razas'] as List<dynamic>?) ?? [];
    return list
        .map((e) => RazaBovina.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<RazaBovina> crearRaza(String nombreRaza) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/razas'),
          headers: _headers(),
          body: jsonEncode({'nombre_raza': nombreRaza}),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    return RazaBovina.fromJson(data['raza'] as Map<String, dynamic>);
  }

  Future<List<LoteFinca>> listarLotes() async {
    final res = await _client
        .get(Uri.parse('$_baseUrl/api/v1/lotes'), headers: _headers())
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['lotes'] as List<dynamic>?) ?? [];
    return list
        .map((e) => LoteFinca.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<LoteFinca> crearLote({
    String? idLote,
    required String nombreLote,
    String tipoLote = 'General',
    String? descripcion,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/lotes'),
          headers: _headers(),
          body: jsonEncode({
            'id_lote': idLote,
            'nombre_lote': nombreLote.trim(),
            'tipo_lote': tipoLote.trim(),
            'descripcion': descripcion?.trim(),
          }),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    return LoteFinca.fromJson(data['lote'] as Map<String, dynamic>);
  }

  Future<void> asignarLoteAnimal({
    required String idAnimal,
    String? idLote,
  }) async {
    final res = await _client
        .patch(
          Uri.parse(
            '$_baseUrl/api/v1/animales/${Uri.encodeComponent(idAnimal)}/lote',
          ),
          headers: _headers(),
          body: jsonEncode({
            'id_lote': (idLote != null && idLote.trim().isNotEmpty)
                ? idLote.trim()
                : null,
          }),
        )
        .timeout(const Duration(seconds: 8));
    _decodeResponse(res);
  }

  Future<List<ToroInseminacion>> listarTorosInseminacion() async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/v1/toros-inseminacion'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['toros_inseminacion'] as List<dynamic>?) ?? [];
    return list
        .map((e) => ToroInseminacion.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ToroInseminacion> crearToroInseminacion({
    String? idToroIa,
    required String codigoPajuela,
    required String nombreToro,
    required String raza,
    String? procedencia,
    int? dosisDisponibles,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/toros-inseminacion'),
          headers: _headers(),
          body: jsonEncode({
            'id_toro_ia': idToroIa,
            'codigo_pajuela': codigoPajuela.trim(),
            'nombre_toro': nombreToro.trim(),
            'raza': raza.trim(),
            'procedencia': procedencia?.trim(),
            'dosis_disponibles': dosisDisponibles,
          }),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    return ToroInseminacion.fromJson(
      data['toro_inseminacion'] as Map<String, dynamic>,
    );
  }

  Future<void> crearAnimalManual({
    String? idAnimal,
    required String numeroIdentificador,
    required String hierro,
    required String nombreAlias,
    required String sexo,
    String? fechaNacimiento,
    required String idRaza,
    String? idLote,
    required String proposito,
    required String condicionFisiologica,
    required bool estaPrenada,
    String? fechaUltimoServicio,
    String? tipoServicioActual,
    String? numeroPadroteServicio,
    String? idToroInseminacionActual,
    String? fechaUltimoParto,
    String? numeroMadre,
    String? numeroPadre,
    required double pesoActualKg,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/animales'),
          headers: _headers(),
          body: jsonEncode({
            'id_animal': idAnimal,
            'numero_identificador': numeroIdentificador,
            'hierro': hierro,
            'nombre_alias': nombreAlias,
            'sexo': sexo,
            'fecha_nacimiento':
                (fechaNacimiento != null && fechaNacimiento.isNotEmpty)
                    ? fechaNacimiento
                    : null,
            'id_raza': idRaza,
            'id_lote': (idLote != null && idLote.isNotEmpty) ? idLote : null,
            'proposito': proposito,
            'condicion_fisiologica': condicionFisiologica,
            'esta_prenada': estaPrenada,
            'fecha_ultimo_servicio':
                (fechaUltimoServicio != null && fechaUltimoServicio.isNotEmpty)
                    ? fechaUltimoServicio
                    : null,
            'tipo_servicio_actual':
                (tipoServicioActual != null && tipoServicioActual.isNotEmpty)
                    ? tipoServicioActual
                    : null,
            'numero_padrote_servicio': (numeroPadroteServicio != null &&
                    numeroPadroteServicio.isNotEmpty)
                ? numeroPadroteServicio
                : null,
            'id_toro_inseminacion_actual': (idToroInseminacionActual != null &&
                    idToroInseminacionActual.isNotEmpty)
                ? idToroInseminacionActual
                : null,
            'fecha_ultimo_parto':
                (fechaUltimoParto != null && fechaUltimoParto.isNotEmpty)
                    ? fechaUltimoParto
                    : null,
            'numero_madre': (numeroMadre != null && numeroMadre.isNotEmpty)
                ? numeroMadre
                : null,
            'numero_padre': (numeroPadre != null && numeroPadre.isNotEmpty)
                ? numeroPadre
                : null,
            'peso_actual_kg': pesoActualKg,
          }),
        )
        .timeout(const Duration(seconds: 10));
    _decodeResponse(res);
  }

  Future<HojaVidaAnimal> obtenerHojaVidaAnimal(String idONumero) async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/v1/animales/${Uri.encodeComponent(idONumero)}'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 8));
    return HojaVidaAnimal.fromApiJson(_decodeResponse(res));
  }

  Future<void> registrarFallecimientoAnimal({
    required String idAnimal,
    required String fechaFallecimiento,
    required String causa,
    String? observaciones,
  }) async {
    final res = await _client
        .post(
          Uri.parse(
            '$_baseUrl/api/v1/animales/${Uri.encodeComponent(idAnimal)}/fallecimiento',
          ),
          headers: _headers(),
          body: jsonEncode({
            'fecha_fallecimiento': fechaFallecimiento,
            'causa': causa.trim(),
            'observaciones':
                (observaciones != null && observaciones.trim().isNotEmpty)
                    ? observaciones.trim()
                    : null,
          }),
        )
        .timeout(const Duration(seconds: 10));
    _decodeResponse(res);
  }

  Future<List<RegistroMuerteAnimal>> listarAnimalesFallecidos() async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/v1/animales?estado=Muerto'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['animales'] as List<dynamic>?) ?? [];
    return list
        .map((e) => RegistroMuerteAnimal.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<VentaCanalRegistro>> listarVentasCanal() async {
    final res = await _client
        .get(Uri.parse('$_baseUrl/api/v1/ventas/canal'), headers: _headers())
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['ventas_canal'] as List<dynamic>?) ?? [];
    return list
        .map((e) => VentaCanalRegistro.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> registrarVentaCanal({
    required String idAnimal,
    required String numeroIdentificador,
    required String fechaBeneficio,
    required double pesoVivoKg,
    required double rendimientoCanalPct,
    required double precioKg,
    required String compradorMatadero,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/ventas/canal'),
          headers: _headers(),
          body: jsonEncode({
            'id_animal': idAnimal,
            'numero_identificador': numeroIdentificador,
            'fecha_beneficio': fechaBeneficio,
            'peso_vivo_kg': pesoVivoKg,
            'rendimiento_canal_pct': rendimientoCanalPct,
            'precio_kg': precioKg,
            'comprador_matadero': compradorMatadero,
          }),
        )
        .timeout(const Duration(seconds: 10));
    _decodeResponse(res);
  }

  Future<List<EventoSanitarioItem>> listarEventosSanitarios() async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/v1/campo/sanidad?limit=60'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['eventos_sanitarios'] as List<dynamic>?) ?? [];
    return list
        .map((e) => EventoSanitarioItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<RegistroOrdenoItem>> listarOrdenos() async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/v1/campo/ordenos?limit=80'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['ordenos'] as List<dynamic>?) ?? [];
    return list
        .map((e) => RegistroOrdenoItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<RegistroPesajeItem>> listarPesajes() async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/v1/campo/pesajes?limit=80'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['pesajes'] as List<dynamic>?) ?? [];
    return list
        .map((e) => RegistroPesajeItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<VentaLecheRegistro>> listarVentasLeche() async {
    final res = await _client
        .get(Uri.parse('$_baseUrl/api/v1/ventas/leche'), headers: _headers())
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['ventas_leche'] as List<dynamic>?) ?? [];
    return list
        .map((e) => VentaLecheRegistro.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> registrarVentaLeche({
    required String fechaDespacho,
    required double litrosVendidos,
    required double precioUnitarioLitro,
    required String compradorDestino,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/ventas/leche'),
          headers: _headers(),
          body: jsonEncode({
            'fecha_despacho': fechaDespacho,
            'litros_vendidos': litrosVendidos,
            'precio_unitario_litro': precioUnitarioLitro,
            'comprador_destino': compradorDestino,
          }),
        )
        .timeout(const Duration(seconds: 10));
    _decodeResponse(res);
  }

  Future<List<EventoReproductivoItem>> listarEventosReproductivos() async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/v1/campo/reproduccion?limit=80'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['eventos_reproductivos'] as List<dynamic>?) ?? [];
    return list
        .map((e) => EventoReproductivoItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<(ResumenFinancieroKpis, List<TransaccionFinancieraItem>)>
      obtenerFinanzasResumenYLibro() async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/v1/finanzas'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final kpis = ResumenFinancieroKpis.fromApiJson(
      (data['kpis'] as Map<String, dynamic>?) ?? {},
    );
    final list = (data['transacciones'] as List<dynamic>?) ?? [];
    final txs = list
        .map(
          (e) => TransaccionFinancieraItem.fromJson(e as Map<String, dynamic>),
        )
        .toList();
    return (kpis, txs);
  }

  Future<void> registrarTransaccionFinanciera({
    required String tipoMovimiento,
    required String categoria,
    required double monto,
    required String fechaTransaccion,
    required String descripcion,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/finanzas'),
          headers: _headers(),
          body: jsonEncode({
            'tipo_movimiento': tipoMovimiento,
            'categoria': categoria,
            'monto': monto,
            'fecha_transaccion': fechaTransaccion,
            'descripcion': descripcion,
          }),
        )
        .timeout(const Duration(seconds: 10));
    _decodeResponse(res);
  }

  Future<List<RegistroAuditoriaItem>> consultarHistorialAuditoria({
    String? rol,
    String? modulo,
    String? origen,
    String? q,
    int limit = 120,
  }) async {
    final queryParams = <String, String>{'limit': '$limit'};
    if (rol != null && rol.isNotEmpty && rol != 'TODOS') {
      queryParams['rol'] = rol;
    }
    if (modulo != null && modulo.isNotEmpty && modulo != 'TODOS') {
      queryParams['modulo'] = modulo;
    }
    if (origen != null && origen.isNotEmpty && origen != 'TODOS') {
      queryParams['origen'] = origen;
    }
    if (q != null && q.trim().isNotEmpty) {
      queryParams['q'] = q.trim();
    }

    final uri = Uri.parse('$_baseUrl/api/v1/admin/historial')
        .replace(queryParameters: queryParams);
    final res = await _client
        .get(uri, headers: _headers())
        .timeout(const Duration(seconds: 8));
    final data = _decodeResponse(res);
    final list = (data['historial'] as List<dynamic>?) ?? [];
    return list
        .map((e) => RegistroAuditoriaItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<
      (
        ConfiguracionFinca,
        List<RazaBovina>,
        List<AnimalCache>,
        List<LoteFinca>,
        List<ToroInseminacion>,
      )> descargarPadronCampo() async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/v1/campo/padron-activo'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 10));
    final data = _decodeResponse(res);

    final cfg = ConfiguracionFinca.fromJson(
      (data['configuracion_campo'] as Map<String, dynamic>?) ?? {},
    );
    final razasRaw = (data['catalogo_razas'] as List<dynamic>?) ?? [];
    final padronRaw = (data['padron_activo'] as List<dynamic>?) ?? [];
    final lotesRaw = (data['lotes'] as List<dynamic>?) ?? [];
    final torosIaRaw = (data['toros_inseminacion'] as List<dynamic>?) ?? [];

    final razas = razasRaw
        .map((e) => RazaBovina.fromJson(e as Map<String, dynamic>))
        .toList();
    final padron = padronRaw
        .map((e) => AnimalCache.fromApiJson(e as Map<String, dynamic>))
        .toList();
    final lotes = lotesRaw
        .map((e) => LoteFinca.fromJson(e as Map<String, dynamic>))
        .toList();
    final torosIa = torosIaRaw
        .map((e) => ToroInseminacion.fromJson(e as Map<String, dynamic>))
        .toList();

    return (cfg, razas, padron, lotes, torosIa);
  }

  Future<List<Map<String, dynamic>>> sincronizarColaLote(
    List<OperacionColaCampo> items,
  ) async {
    final operaciones = items.map((op) {
      final millis =
          DateTime.tryParse(op.fechaHoraCapturaIso)?.millisecondsSinceEpoch ??
              DateTime.now().millisecondsSinceEpoch;
      return {
        'clave_envio_origen': op.claveEnvioOrigen,
        'tipo_operacion': op.tipoOperacion,
        'payload': op.payload,
        'fecha_hora_captura': millis,
      };
    }).toList();

    final res = await _client
        .post(
          Uri.parse('$_baseUrl/api/v1/campo/sincronizar-lote'),
          headers: _headers(),
          body: jsonEncode({'operaciones': operaciones}),
        )
        .timeout(const Duration(seconds: 15));
    final data = _decodeResponse(res);
    final resultados = (data['resultados'] as List<dynamic>?) ?? [];
    return resultados.cast<Map<String, dynamic>>();
  }
}
