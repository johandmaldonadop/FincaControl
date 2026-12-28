import 'dart:collection';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/app_models.dart';
import '../services/api_service.dart';
import '../services/local_sqlite_service.dart';
import '../services/secure_token_store.dart';

/// Estado persistido de arranque de la aplicación (estándar Play Store).
class EstadoArranqueLocal {
  final bool onboardingCompletado;
  final String modoPreferido; // 'NUBE' | 'LOCAL'
  final UsuarioSistema? usuarioSesionActiva;
  final String urlServidor;

  const EstadoArranqueLocal({
    required this.onboardingCompletado,
    required this.modoPreferido,
    required this.usuarioSesionActiva,
    required this.urlServidor,
  });
}

/// Repositorio central híbrido (Local-First + Sincronización Automática a SQLite Cloud):
/// Mantiene las estructuras O(1) y FIFO en memoria respaldadas por SQLite local
/// y sincroniza todo contra /api/v1 en cuanto detecta conexión disponible.
class FincaRepository {
  static const String _kOnboardingDone = 'fc_onboarding_done_v2';
  static const String _kModoPreferido = 'fc_storage_mode_v2';
  static const String _kApiUrl = 'fc_api_url';
  static const String _kUserJson = 'fc_user_json';
  // Claves legacy eliminadas en MEJ-02 (se borran si existían en instalaciones previas)
  static const String _kLegacyJwtToken = 'fc_jwt_token';
  static const String _kLegacySyncLogin = 'fc_session_sync_login';
  static const String _kLegacySyncCred = 'fc_session_sync_cred';

  final ApiService api;
  final LocalSqliteService localDb;
  final SecureTokenStore tokenStore;
  final Uuid _uuid = const Uuid();

  // Estructuras en memoria O(1) y FIFO:
  final Map<String, AnimalCache> _mapaPadronPorNumero = {};
  final Set<String> _retirosActivosSet = {};
  final Queue<OperacionColaCampo> _colaFifo = Queue<OperacionColaCampo>();

  FincaRepository({
    required this.api,
    required this.localDb,
    SecureTokenStore? tokenStore,
  }) : tokenStore =
            tokenStore ?? SecureTokenStore(usarMemoria: localDb.usarMemoria);

  List<AnimalCache> get listaPadronMemoria =>
      _mapaPadronPorNumero.values.toList()
        ..sort(
          (a, b) => ReglasZootecnicas.compararNumeroNatural(
            a.numeroIdentificador,
            b.numeroIdentificador,
          ),
        );

  List<OperacionColaCampo> get colaPendienteMemoria => _colaFifo.toList();
  int get cantidadColaPendiente => _colaFifo.length;

  /// Derivación PBKDF2-HMAC-SHA256 con salt aleatorio por cuenta (MEJ-02).
  String calcularHashOffline(String login, String credencial) {
    final normLogin = login.trim().toLowerCase().replaceAll(' ', '');
    final normCred = credencial.trim();
    final rng = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final saltHex = saltBytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final derived = _pbkdf2HmacSha256(
      password: '$normLogin::$normCred',
      saltBytes: saltBytes,
      iterations: 5000,
    );
    return 'pbkdf2_v1\$$saltHex\$$derived';
  }

  bool verificarCredencialOffline(
    String login,
    String credencial,
    String? hashGuardado,
  ) {
    if (hashGuardado == null || hashGuardado.isEmpty) return false;
    final normLogin = login.trim().toLowerCase().replaceAll(' ', '');
    final normCred = credencial.trim();

    if (hashGuardado.startsWith('pbkdf2_v1\$')) {
      final parts = hashGuardado.split('\$');
      if (parts.length != 3) return false;
      final saltHex = parts[1];
      final expectedHex = parts[2];
      final saltBytes = _hexToBytes(saltHex);
      if (saltBytes.isEmpty) return false;
      final actualHex = _pbkdf2HmacSha256(
        password: '$normLogin::$normCred',
        saltBytes: saltBytes,
        iterations: 5000,
      );
      return _constantTimeEquals(actualHex, expectedHex);
    }

    // Compatibilidad con hashes SHA-256 previos hasta que el usuario inicie sesión
    final legacyBytes = utf8.encode('fincacontrol_auth_v2::$normLogin::$normCred');
    final legacyHash = sha256.convert(legacyBytes).toString();
    return _constantTimeEquals(legacyHash, hashGuardado);
  }

  String _pbkdf2HmacSha256({
    required String password,
    required List<int> saltBytes,
    required int iterations,
  }) {
    final hmac = Hmac(sha256, utf8.encode(password));
    final block1 = Uint8List(saltBytes.length + 4);
    for (var i = 0; i < saltBytes.length; i++) {
      block1[i] = saltBytes[i];
    }
    block1[saltBytes.length + 3] = 1;

    var u = hmac.convert(block1).bytes;
    final out = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  List<int> _hexToBytes(String hex) {
    if (hex.length.isOdd) return const [];
    final out = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      final byte = int.tryParse(hex.substring(i, i + 2), radix: 16);
      if (byte == null) return const [];
      out.add(byte);
    }
    return out;
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  void _reconstruirIndicesEnMemoria(List<AnimalCache> padron) {
    _mapaPadronPorNumero.clear();
    _retirosActivosSet.clear();
    for (final a in padron) {
      _mapaPadronPorNumero[a.numeroIdentificador] = a;
      if (a.tieneRetiroActivo) {
        _retirosActivosSet.add(a.numeroIdentificador);
      }
    }
  }

  List<AnimalCache> buscarEnCorral(
    String query, {
    String filtroChip = 'TODAS',
    String? filtroLoteId,
    bool ordenDescendente = false,
  }) {
    Iterable<AnimalCache> base = _mapaPadronPorNumero.values;

    if (filtroLoteId != null && filtroLoteId.isNotEmpty) {
      if (filtroLoteId == 'SIN_LOTE') {
        base = base.where((a) => a.idLote == null || a.idLote!.isEmpty);
      } else {
        base = base.where((a) => a.idLote == filtroLoteId);
      }
    }

    if (filtroChip == 'PARIDAS' || filtroChip == 'PARA_ORDENO') {
      base = base.where((a) => a.disponibleParaOrdeno);
    } else if (filtroChip == 'RETIRO') {
      base =
          base.where((a) => _retirosActivosSet.contains(a.numeroIdentificador));
    } else if (filtroChip == 'PRENADAS') {
      base = base.where((a) => a.estaPrenada);
    } else if (filtroChip == 'POR_PARIR_240') {
      base = base.where((a) => a.porParir240);
    } else if (filtroChip == 'VACAS_VACIAS') {
      base = base.where((a) => a.esVacaVacia);
    } else if (filtroChip == 'NOVILLAS_VACIAS') {
      base = base.where((a) => a.esNovillaVacia);
    } else if (filtroChip == 'ESCOTERO') {
      base = base.where((a) => a.esVacaEscotera);
    } else if (filtroChip == 'MACHOS') {
      base = base.where((a) => a.sexo == 'Macho');
    } else if (filtroChip == 'CRIAS_LEVANTE') {
      base = base.where((a) => a.esCriaOLevante);
    } else if (filtroChip.startsWith('CAT:')) {
      final catTarget = filtroChip.substring(4);
      base = base.where(
        (a) =>
            ReglasZootecnicas.normalizarCondicion(a.condicionFisiologica) ==
            catTarget,
      );
    }

    int comparador(AnimalCache a, AnimalCache b) {
      final cmp = ReglasZootecnicas.compararNumeroNatural(
        a.numeroIdentificador,
        b.numeroIdentificador,
      );
      return ordenDescendente ? -cmp : cmp;
    }

    final clean = query.trim().replaceAll('#', '');
    if (clean.isEmpty) {
      final list = base.toList()..sort(comparador);
      return list;
    }

    if (filtroChip == 'TODAS' &&
        (filtroLoteId == null || filtroLoteId.isEmpty) &&
        _mapaPadronPorNumero.containsKey(clean)) {
      return [_mapaPadronPorNumero[clean]!];
    }

    final qLower = clean.toLowerCase();
    final res = base.where((a) {
      return a.numeroIdentificador.toLowerCase().contains(qLower) ||
          a.nombreAlias.toLowerCase().contains(qLower) ||
          a.hierro.toLowerCase().contains(qLower) ||
          a.nombreRaza.toLowerCase().contains(qLower) ||
          (a.nombreLote?.toLowerCase().contains(qLower) ?? false) ||
          a.condicionFisiologica.toLowerCase().contains(qLower);
    }).toList()
      ..sort(comparador);
    return res;
  }

  bool animalEnRetiroO1(String numeroIdentificador) {
    return _retirosActivosSet
        .contains(numeroIdentificador.trim().replaceAll('#', ''));
  }

  AnimalCache? obtenerAnimalPorNumeroO1(String numeroIdentificador) {
    return _mapaPadronPorNumero[
        numeroIdentificador.trim().replaceAll('#', '')];
  }

  // --- Lectura y escritura de cachés locales en SQLite ---

  Future<List<CuentaLocalCache>> leerCuentasLocales() async {
    final raw = await localDb.leerReferenciaJson('USUARIOS_AUTH_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => CuentaLocalCache.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> _guardarCuentasLocales(List<CuentaLocalCache> cuentas) async {
    await localDb.guardarReferenciaJson(
      'USUARIOS_AUTH_CACHE',
      cuentas.map((c) => c.toJson()).toList(),
    );
  }

  Future<void> _upsertCuentaLocal(
    UsuarioSistema user, {
    String? credencialPlana,
  }) async {
    final cuentas = await leerCuentasLocales();
    final loginKey = user.identificadorAcceso.trim().toLowerCase();
    final nuevoHash = credencialPlana != null && credencialPlana.isNotEmpty
        ? calcularHashOffline(loginKey, credencialPlana)
        : null;

    final idx = cuentas.indexWhere(
      (c) =>
          c.usuario.idUsuario == user.idUsuario ||
          c.usuario.identificadorAcceso.toLowerCase() == loginKey,
    );

    if (idx >= 0) {
      cuentas[idx] = CuentaLocalCache(
        usuario: user,
        credencialHashOffline: nuevoHash ?? cuentas[idx].credencialHashOffline,
      );
    } else {
      cuentas.add(
        CuentaLocalCache(usuario: user, credencialHashOffline: nuevoHash),
      );
    }
    await _guardarCuentasLocales(cuentas);
  }

  Future<void> _fusionarDirectorioRemotoConLocal(
    List<UsuarioSistema> remotos,
  ) async {
    final locales = await leerCuentasLocales();
    final mapaPorLogin = <String, CuentaLocalCache>{
      for (final c in locales)
        c.usuario.identificadorAcceso.toLowerCase(): c,
    };

    for (final r in remotos) {
      final key = r.identificadorAcceso.toLowerCase();
      final previo = mapaPorLogin[key];
      mapaPorLogin[key] = CuentaLocalCache(
        usuario: r,
        credencialHashOffline: previo?.credencialHashOffline,
      );
    }
    await _guardarCuentasLocales(mapaPorLogin.values.toList());
  }

  Future<ConfiguracionFinca> leerConfiguracionCacheada() async {
    final raw = await localDb.leerReferenciaJson('PARAMETROS_CAMPO');
    if (raw != null && raw.isNotEmpty) {
      return ConfiguracionFinca.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    }
    return ConfiguracionFinca.vaciaInicial();
  }

  Future<List<RazaBovina>> leerRazasCacheadas() async {
    final raw = await localDb.leerReferenciaJson('CATALOGO_RAZAS');
    if (raw != null && raw.isNotEmpty) {
      final list = jsonDecode(raw) as List<dynamic>;
      if (list.isNotEmpty) {
        return list
            .map((e) => RazaBovina.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    }
    final base = RazaBovina.catalogoBaseInicial();
    await localDb.guardarReferenciaJson(
      'CATALOGO_RAZAS',
      base.map((r) => r.toJson()).toList(),
    );
    return base;
  }

  Future<List<LoteFinca>> leerLotesCacheados() async {
    final raw = await localDb.leerReferenciaJson('LOTES_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    final base = list
        .map((e) => LoteFinca.fromJson(e as Map<String, dynamic>))
        .toList();
    // Recalcular cantidad real desde el padrón en memoria para reflejar altas/movimientos offline
    return base.map((l) {
      final count = _mapaPadronPorNumero.values
          .where((a) => a.idLote == l.idLote)
          .length;
      return LoteFinca(
        idLote: l.idLote,
        nombreLote: l.nombreLote,
        tipoLote: l.tipoLote,
        descripcion: l.descripcion,
        activo: l.activo,
        cantidadAnimales: count,
      );
    }).toList();
  }

  Future<void> guardarLotesCache(List<LoteFinca> lotes) async {
    await localDb.guardarReferenciaJson(
      'LOTES_CACHE',
      lotes.map((l) => l.toJson()).toList(),
    );
  }

  Future<List<ToroInseminacion>> leerTorosIaCacheados() async {
    final raw = await localDb.leerReferenciaJson('TOROS_IA_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => ToroInseminacion.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> guardarTorosIaCache(List<ToroInseminacion> toros) async {
    await localDb.guardarReferenciaJson(
      'TOROS_IA_CACHE',
      toros.map((t) => t.toJson()).toList(),
    );
  }

  Future<ResumenEjecutivoAdmin?> leerResumenAdminCacheado() async {
    final raw = await localDb.leerReferenciaJson('RESUMEN_ADMIN_CACHE');
    if (raw == null || raw.isEmpty) return null;
    return ResumenEjecutivoAdmin.fromApiJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
  }

  Future<List<VentaCanalRegistro>> leerVentasCanalCacheadas() async {
    final raw = await localDb.leerReferenciaJson('VENTAS_CANAL_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => VentaCanalRegistro.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> guardarVentasCanalCache(List<VentaCanalRegistro> ventas) async {
    await localDb.guardarReferenciaJson(
      'VENTAS_CANAL_CACHE',
      ventas.map((v) => v.toJson()).toList(),
    );
  }

  Future<List<RegistroMuerteAnimal>> leerMuertesCacheadas() async {
    final raw = await localDb.leerReferenciaJson('MUERTES_HIST_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => RegistroMuerteAnimal.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> guardarMuertesCache(List<RegistroMuerteAnimal> muertes) async {
    await localDb.guardarReferenciaJson(
      'MUERTES_HIST_CACHE',
      muertes.map((m) => m.toJson()).toList(),
    );
  }

  Future<double?> leerLitrosTanqueCache() async {
    final raw = await localDb.leerReferenciaJson('TANQUE_LOCAL_LITROS');
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      return (decoded['litros_disponibles'] as num?)?.toDouble();
    }
    return null;
  }

  Future<void> guardarLitrosTanqueCache(double litros) async {
    final clean = litros < 0 ? 0.0 : double.parse(litros.toStringAsFixed(2));
    await localDb.guardarReferenciaJson('TANQUE_LOCAL_LITROS', {
      'litros_disponibles': clean,
    });
  }

  Future<List<EventoSanitarioItem>> leerSanidadCacheada() async {
    final raw = await localDb.leerReferenciaJson('SANIDAD_HIST_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => EventoSanitarioItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> guardarSanidadCache(List<EventoSanitarioItem> items) async {
    await localDb.guardarReferenciaJson(
      'SANIDAD_HIST_CACHE',
      items.map((e) => e.toJson()).toList(),
    );
  }

  Future<List<RegistroOrdenoItem>> leerOrdenosCacheados() async {
    final raw = await localDb.leerReferenciaJson('ORDENOS_HIST_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => RegistroOrdenoItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> guardarOrdenosCache(List<RegistroOrdenoItem> items) async {
    await localDb.guardarReferenciaJson(
      'ORDENOS_HIST_CACHE',
      items.map((e) => e.toJson()).toList(),
    );
  }

  Future<List<VentaLecheRegistro>> leerVentasLecheCacheadas() async {
    final raw = await localDb.leerReferenciaJson('VENTAS_LECHE_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => VentaLecheRegistro.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> guardarVentasLecheCache(List<VentaLecheRegistro> items) async {
    await localDb.guardarReferenciaJson(
      'VENTAS_LECHE_CACHE',
      items.map((e) => e.toJson()).toList(),
    );
  }

  Future<List<RegistroPesajeItem>> leerPesajesCacheados() async {
    final raw = await localDb.leerReferenciaJson('PESAJES_HIST_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => RegistroPesajeItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> guardarPesajesCache(List<RegistroPesajeItem> items) async {
    await localDb.guardarReferenciaJson(
      'PESAJES_HIST_CACHE',
      items.map((e) => e.toJson()).toList(),
    );
  }

  Future<List<EventoReproductivoItem>> leerReproduccionCacheada() async {
    final raw = await localDb.leerReferenciaJson('REPRODUCCION_HIST_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => EventoReproductivoItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> guardarReproduccionCache(
    List<EventoReproductivoItem> items,
  ) async {
    await localDb.guardarReferenciaJson(
      'REPRODUCCION_HIST_CACHE',
      items.map((e) => e.toJson()).toList(),
    );
  }

  Future<List<TransaccionFinancieraItem>> leerFinanzasCacheadas() async {
    final raw = await localDb.leerReferenciaJson('FINANZAS_TX_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map(
          (e) => TransaccionFinancieraItem.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  Future<void> guardarFinanzasCache(
    List<TransaccionFinancieraItem> items,
  ) async {
    await localDb.guardarReferenciaJson(
      'FINANZAS_TX_CACHE',
      items.map((e) => e.toJson()).toList(),
    );
  }

  Future<List<RegistroAuditoriaItem>> leerAuditoriaCacheada() async {
    final raw = await localDb.leerReferenciaJson('AUDITORIA_HIST_CACHE');
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => RegistroAuditoriaItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> guardarAuditoriaCache(
    List<RegistroAuditoriaItem> items,
  ) async {
    await localDb.guardarReferenciaJson(
      'AUDITORIA_HIST_CACHE',
      items.map((e) => e.toJson()).toList(),
    );
  }

  Future<ResumenFinancieroKpis> construirResumenFinancieroLocal() async {
    final txs = await leerFinanzasCacheadas();
    final ordenos = await leerOrdenosCacheados();
    double totalLitros = 0.0;
    for (final o in ordenos) {
      totalLitros += o.cantidadLitros;
    }
    return ResumenFinancieroKpis.calcular(
      transacciones: txs,
      totalLitrosProducidos: totalLitros,
    );
  }

  Future<List<RegistroAuditoriaItem>> construirAuditoriaCombinadaLocal({
    UsuarioSistema? usuarioActual,
  }) async {
    final base = await leerAuditoriaCacheada();
    final sintetizados = <RegistroAuditoriaItem>[];
    for (final op in _colaFifo.toList().reversed) {
      final ts = DateTime.tryParse(op.fechaHoraCapturaIso)
              ?.millisecondsSinceEpoch ??
          DateTime.now().millisecondsSinceEpoch;
      final p = op.payload;
      final resumen = p.entries
          .where((e) => e.value != null && e.key != 'credencial')
          .take(3)
          .map((e) => '${e.key}: ${e.value}')
          .join(' • ');
      sintetizados.add(
        RegistroAuditoriaItem(
          idEventoAuditoria: 'loc-${op.claveEnvioOrigen}',
          nombreUsuario: usuarioActual?.nombreCompleto ?? 'Usuario Local',
          identificadorAcceso: usuarioActual?.identificadorAcceso ?? 'local',
          rolMomento: usuarioActual?.rol.apiValue ?? 'OPERADOR',
          modulo: _moduloParaOperacionCola(op.tipoOperacion),
          tipoAccion: _etiquetaAccionCola(op.tipoOperacion),
          entidadAfectada: op.tipoOperacion,
          origenConectividad: 'LOCAL_PENDIENTE',
          fechaHoraServidorMs: ts,
          resumenDatos: resumen,
        ),
      );
    }
    return [...sintetizados, ...base];
  }

  String _moduloParaOperacionCola(String tipo) {
    switch (tipo) {
      case 'ORDENO':
        return 'Ordeño';
      case 'PESAJE':
        return 'Pesaje';
      case 'SANIDAD':
        return 'Sanidad';
      case 'REPRODUCCION':
        return 'Reproducción';
      case 'CREAR_ANIMAL':
        return 'Ganado';
      case 'VENTA_CANAL':
        return 'Ventas Canal';
      case 'VENTA_LECHE':
        return 'Ventas Leche';
      case 'TRANSACCION_FINANCIERA':
        return 'Finanzas';
      case 'CREAR_USUARIO':
      case 'ACTUALIZAR_USUARIO':
      case 'ESTADO_USUARIO':
        return 'Usuarios';
      case 'CONFIGURACION':
      case 'CREAR_RAZA':
        return 'Configuración';
      default:
        return 'Sistema';
    }
  }

  String _etiquetaAccionCola(String tipo) {
    switch (tipo) {
      case 'ORDENO':
        return 'Registro de Ordeño (Cola Local)';
      case 'PESAJE':
        return 'Pesaje en Manga (Cola Local)';
      case 'SANIDAD':
        return 'Evento Sanitario (Cola Local)';
      case 'REPRODUCCION':
        return 'Evento Reproductivo / Parto (Cola Local)';
      case 'CREAR_ANIMAL':
        return 'Alta de Ejemplar en Censo';
      case 'VENTA_CANAL':
        return 'Liquidación en Canal';
      case 'VENTA_LECHE':
        return 'Despacho Comercial de Leche';
      case 'TRANSACCION_FINANCIERA':
        return 'Asiento de Caja / Costo Directo';
      default:
        return tipo;
    }
  }

  Future<ResumenEjecutivoAdmin> construirResumenLocalActual() async {
    final cfg = await leerConfiguracionCacheada();
    final previo = await leerResumenAdminCacheado();
    final ventasCanalLocal = await leerVentasCanalCacheadas();
    final litrosTanqueLocal = await leerLitrosTanqueCache();
    final ordenosLocal = await leerOrdenosCacheados();
    final hoyPrefijo = DateTime.now().toIso8601String().substring(0, 10);

    double ordenadoAptoHoy = 0.0;
    for (final o in ordenosLocal) {
      if (o.fechaHora.startsWith(hoyPrefijo) && !o.esDescarte) {
        ordenadoAptoHoy += o.cantidadLitros;
      }
    }

    double ingresosPendientes = 0.0;
    for (final op in _colaFifo) {
      if (op.tipoOperacion == 'VENTA_CANAL') {
        final pv = (op.payload['peso_vivo_kg'] as num?)?.toDouble() ?? 0.0;
        final pk = (op.payload['precio_kg'] as num?)?.toDouble() ?? 0.0;
        ingresosPendientes += double.parse((pv * pk).toStringAsFixed(2));
      } else if (op.tipoOperacion == 'VENTA_LECHE') {
        final lv = (op.payload['litros_vendidos'] as num?)?.toDouble() ?? 0.0;
        final pu =
            (op.payload['precio_unitario_litro'] as num?)?.toDouble() ?? 0.0;
        ingresosPendientes += double.parse((lv * pu).toStringAsFixed(2));
      }
    }

    final baseResumen = ResumenEjecutivoAdmin.desdeEstadoLocal(
      cfg: cfg,
      padron: listaPadronMemoria,
      litrosOrdenadosColaHoy: 0.0,
      ventasCanalLocalCount: ventasCanalLocal.length,
      ingresosCanalPendientesUsd: ingresosPendientes,
      previoCacheado: previo,
    );

    final finanzasLocal = await leerFinanzasCacheadas();
    double utilidadFinal = baseResumen.utilidadEnCajaUsd;
    if (finanzasLocal.isNotEmpty) {
      final kpisFin = await construirResumenFinancieroLocal();
      utilidadFinal = kpisFin.utilidadNeta;
    }

    return ResumenEjecutivoAdmin(
      lecheEnTanqueLitros:
          litrosTanqueLocal ?? baseResumen.lecheEnTanqueLitros,
      capacidadTanqueLitros: cfg.capacidadTanqueLitros,
      ordenadoHoyLitros: ordenadoAptoHoy > baseResumen.ordenadoHoyLitros
          ? ordenadoAptoHoy
          : baseResumen.ordenadoHoyLitros,
      rebanoActivoTotal: baseResumen.rebanoActivoTotal,
      hembrasPrenadas: baseResumen.hembrasPrenadas,
      beneficiadosEnCanal: baseResumen.beneficiadosEnCanal,
      animalesEnRetiroSanitario: baseResumen.animalesEnRetiroSanitario,
      utilidadEnCajaUsd: utilidadFinal,
      alertas: baseResumen.alertas,
    );
  }

  // --- Estado de Arranque y Sesión ---

  Future<EstadoArranqueLocal> restaurarEstadoArranque() async {
    await localDb.init();
    final prefs = await SharedPreferences.getInstance();

    final savedUrl = prefs.getString(_kApiUrl);
    if (savedUrl != null && savedUrl.isNotEmpty) {
      api.setBaseUrl(savedUrl);
    }

    final cachedPadron = await localDb.leerPadronActivo();
    _reconstruirIndicesEnMemoria(cachedPadron);

    final colaGuardada = await localDb.leerColaPendienteFifo();
    _colaFifo
      ..clear()
      ..addAll(colaGuardada);

    bool onboardingDone = prefs.getBool(_kOnboardingDone) ?? false;
    String modo = prefs.getString(_kModoPreferido) ?? 'LOCAL';

    if (!onboardingDone) {
      final instRaw = await localDb.leerReferenciaJson('ESTADO_INSTALACION');
      if (instRaw != null && instRaw.isNotEmpty) {
        final map = jsonDecode(instRaw) as Map<String, dynamic>;
        onboardingDone = map['onboarding_completado'] == true;
        modo = map['modo_preferido']?.toString() ?? modo;
      }
    }

    // MEJ-02: Limpiar claves inseguras de versiones previas si existieran
    if (prefs.containsKey(_kLegacySyncCred) ||
        prefs.containsKey(_kLegacySyncLogin) ||
        prefs.containsKey(_kLegacyJwtToken)) {
      final legacyJwt = prefs.getString(_kLegacyJwtToken);
      if (legacyJwt != null && legacyJwt.isNotEmpty) {
        final existing = await tokenStore.leerAccessToken();
        if (existing == null || existing.isEmpty) {
          await tokenStore.guardarTokens(accessToken: legacyJwt);
        }
      }
      await prefs.remove(_kLegacyJwtToken);
      await prefs.remove(_kLegacySyncLogin);
      await prefs.remove(_kLegacySyncCred);
    }

    final token = await tokenStore.leerAccessToken();
    final refreshToken = await tokenStore.leerRefreshToken();
    if (token != null && token.isNotEmpty) {
      api.setToken(token, refreshToken: refreshToken);
    }

    UsuarioSistema? activeUser;
    final userRaw = prefs.getString(_kUserJson);
    if (onboardingDone && userRaw != null && userRaw.isNotEmpty) {
      activeUser =
          UsuarioSistema.fromJson(jsonDecode(userRaw) as Map<String, dynamic>);
    } else if (onboardingDone && modo == 'SOLO_LOCAL') {
      activeUser = const UsuarioSistema(
        idUsuario: 'usr-local-propietario',
        nombreCompleto: 'Propietario',
        cedulaTelefono: null,
        cargoFinca: 'Propietario (Modo Local)',
        identificadorAcceso: 'modo_local',
        rol: RolUsuario.administrador,
        activo: true,
      );
    }

    return EstadoArranqueLocal(
      onboardingCompletado: onboardingDone,
      modoPreferido: modo,
      usuarioSesionActiva: activeUser,
      urlServidor: api.baseUrl,
    );
  }

  Future<void> _marcarOnboardingCompletado({
    required String modoPreferido,
    required UsuarioSistema usuarioActivo,
    String? jwtToken,
    String? refreshToken,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnboardingDone, true);
    await prefs.setString(_kModoPreferido, modoPreferido);
    await prefs.setString(_kUserJson, jsonEncode(usuarioActivo.toJson()));
    if (jwtToken != null && jwtToken.isNotEmpty) {
      api.setToken(jwtToken, refreshToken: refreshToken);
      await tokenStore.guardarTokens(
        accessToken: jwtToken,
        refreshToken: refreshToken,
      );
    }
    await localDb.guardarReferenciaJson('ESTADO_INSTALACION', {
      'onboarding_completado': true,
      'modo_preferido': modoPreferido,
      'actualizado_en': DateTime.now().toIso8601String(),
    });
  }

  Future<void> guardarUrlServidor(String url) async {
    api.setBaseUrl(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kApiUrl, api.baseUrl);
  }

  // --- Flujos de Configuración Inicial de Primera Vez (Estándar Play Store) ---

  /// Flujo Nube: Conectar ahora a Internet (SQLite Cloud / Render), verificar unicidad y crear Finca aislada.
  Future<UsuarioSistema> completarOnboardingEnNube({
    required String nombreCompleto,
    required String cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String credencial,
    required ConfiguracionFinca configuracion,
  }) async {
    final loginClean =
        identificadorAcceso.trim().toLowerCase().replaceAll(' ', '');
    final (disponible, msgDisp) =
        await api.verificarDisponibilidadUsuario(loginClean);
    if (!disponible) {
      throw ApiException(msgDisp, statusCode: 409);
    }

    final idLocal = 'usr-${_uuid.v4()}';
    final (token, refreshToken, user, cfgRemota) = await api.bootstrapInicial(
      idUsuario: idLocal,
      nombreCompleto: nombreCompleto,
      cedulaTelefono: cedulaTelefono,
      cargoFinca: cargoFinca,
      identificadorAcceso: loginClean,
      credencial: credencial,
      configuracion: configuracion,
      origenConectividad: 'ONLINE_DIRECTO',
    );

    await localDb.guardarReferenciaJson('PARAMETROS_CAMPO', cfgRemota.toJson());
    await _upsertCuentaLocal(user, credencialPlana: credencial);
    await _marcarOnboardingCompletado(
      modoPreferido: 'NUBE',
      usuarioActivo: user,
      jwtToken: token,
      refreshToken: refreshToken,
    );
    await sincronizarCacheDesdeServidor();
    return user;
  }

  /// Flujo Modo Local Puro (Sin Cuenta ni Internet):
  /// Solo guarda los datos de la finca en el SQLite del teléfono y NO intenta subir nada a la nube
  /// hasta que el usuario decida voluntariamente crear una cuenta verificada con conexión.
  Future<UsuarioSistema> completarOnboardingSoloLocal({
    required ConfiguracionFinca configuracion,
  }) async {
    final userLocal = UsuarioSistema(
      idUsuario: 'usr-local-propietario',
      nombreCompleto: 'Propietario',
      cedulaTelefono: null,
      cargoFinca: 'Propietario (Modo Local)',
      identificadorAcceso: 'modo_local',
      rol: RolUsuario.administrador,
      activo: true,
      ultimoAccesoEn: DateTime.now().millisecondsSinceEpoch,
    );

    await localDb.guardarReferenciaJson(
      'PARAMETROS_CAMPO',
      configuracion.toJson(),
    );
    await leerRazasCacheadas();
    await _marcarOnboardingCompletado(
      modoPreferido: 'SOLO_LOCAL',
      usuarioActivo: userLocal,
      jwtToken: null,
    );
    return userLocal;
  }

  /// Puente Local -> Nube:
  /// Exige conexión a internet, verifica en vivo que el nombre de usuario esté disponible globalmente,
  /// crea la cuenta y su nueva finca aislada en la nube y sube todos los registros locales acumulados.
  Future<(UsuarioSistema, int)> migrarFincaLocalANube({
    required String nombreCompleto,
    required String cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String credencial,
  }) async {
    final loginClean =
        identificadorAcceso.trim().toLowerCase().replaceAll(' ', '');
    if (loginClean.length < 3) {
      throw const ApiException(
        'El nombre de usuario debe tener al menos 3 caracteres.',
      );
    }

    final servidorOk = await api.verificarSaludServidor();
    if (!servidorOk) {
      throw const ApiException(
        'Necesitas conexión a internet para crear tu cuenta y verificar que el nombre de usuario esté disponible.',
      );
    }

    final (disponible, msgDisp) =
        await api.verificarDisponibilidadUsuario(loginClean);
    if (!disponible) {
      throw ApiException(msgDisp, statusCode: 409);
    }

    final cfgLocal = await leerConfiguracionCacheada();
    final idUsuario = 'usr-${_uuid.v4()}';
    final (token, refreshToken, userRemoto, cfgRemota) =
        await api.bootstrapInicial(
      idUsuario: idUsuario,
      nombreCompleto: nombreCompleto,
      cedulaTelefono: cedulaTelefono,
      cargoFinca:
          cargoFinca.trim().isEmpty ? 'Propietario / Administrador' : cargoFinca,
      identificadorAcceso: loginClean,
      credencial: credencial,
      configuracion: cfgLocal,
      origenConectividad: 'ONLINE_DIRECTO',
    );

    // Eliminar cualquier BOOTSTRAP_INICIAL previo si existía en cola para no duplicarlo
    final bootstrapsPrevios = _colaFifo
        .where((op) => op.tipoOperacion == 'BOOTSTRAP_INICIAL')
        .toList();
    for (final b in bootstrapsPrevios) {
      await localDb.eliminarDeCola(b.claveEnvioOrigen);
    }
    final restantes = await localDb.leerColaPendienteFifo();
    _colaFifo
      ..clear()
      ..addAll(restantes);

    await localDb.guardarReferenciaJson('PARAMETROS_CAMPO', cfgRemota.toJson());
    await _guardarCuentasLocales([]); // Limpia marcador local sin cuenta
    await _upsertCuentaLocal(userRemoto, credencialPlana: credencial);
    await _marcarOnboardingCompletado(
      modoPreferido: 'NUBE',
      usuarioActivo: userRemoto,
      jwtToken: token,
      refreshToken: refreshToken,
    );

    final subidos = await sincronizarColaFifo();
    await sincronizarCacheDesdeServidor();
    return (userRemoto, subidos);
  }

  /// Opción B del Paso 3: Guardar en Local y usar la app sin internet.
  /// Encola BOOTSTRAP_INICIAL para enviar todo automáticamente cuando haya conexión.
  Future<UsuarioSistema> completarOnboardingEnLocal({
    required String nombreCompleto,
    required String cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String credencial,
    required ConfiguracionFinca configuracion,
  }) async {
    final loginClean =
        identificadorAcceso.trim().toLowerCase().replaceAll(' ', '');
    final idUsuario = 'usr-${_uuid.v4()}';

    final user = UsuarioSistema(
      idUsuario: idUsuario,
      nombreCompleto: nombreCompleto.trim(),
      cedulaTelefono:
          cedulaTelefono.trim().isEmpty ? null : cedulaTelefono.trim(),
      cargoFinca: cargoFinca.trim().isEmpty
          ? 'Propietario / Administrador General'
          : cargoFinca.trim(),
      identificadorAcceso: loginClean,
      rol: RolUsuario.administrador,
      activo: true,
      ultimoAccesoEn: DateTime.now().millisecondsSinceEpoch,
    );

    await localDb.guardarReferenciaJson(
      'PARAMETROS_CAMPO',
      configuracion.toJson(),
    );
    await leerRazasCacheadas();
    await _upsertCuentaLocal(user, credencialPlana: credencial);

    // Encolamos el bootstrap inicial para que en cuanto exista conexión se respalde en SQLite Cloud
    await encolarOperacionPendiente(
      tipoOperacion: 'BOOTSTRAP_INICIAL',
      endpointDestino: '/api/v1/auth/bootstrap-inicial',
      payload: {
        'id_usuario': idUsuario,
        'nombre_completo': user.nombreCompleto,
        'cedula_telefono': user.cedulaTelefono,
        'cargo_finca': user.cargoFinca,
        'identificador_acceso': user.identificadorAcceso,
        'credencial': credencial.trim(),
        'configuracion': configuracion.toJson(),
      },
    );

    await _marcarOnboardingCompletado(
      modoPreferido: 'LOCAL',
      usuarioActivo: user,
      jwtToken: null,
    );
    return user;
  }

  /// Para un segundo teléfono que descarga la app y quiere conectarse a una finca ya registrada en la nube.
  Future<UsuarioSistema> vincularDispositivoFincaExistente({
    required String login,
    required String credencial,
  }) async {
    final (token, refreshToken, user) = await api.login(
      identificadorAcceso: login,
      credencial: credencial,
    );
    await _upsertCuentaLocal(user, credencialPlana: credencial);
    await _marcarOnboardingCompletado(
      modoPreferido: 'NUBE',
      usuarioActivo: user,
      jwtToken: token,
      refreshToken: refreshToken,
    );
    await sincronizarCacheDesdeServidor();
    if (user.rol == RolUsuario.administrador) {
      try {
        final dir = await api.listarUsuarios();
        await _fusionarDirectorioRemotoConLocal(dir);
      } catch (_) {}
    }
    return user;
  }

  // --- Inicio y Cierre de Sesión (Con soporte Online y Offline) ---

  /// Retorna (UsuarioSistema usuario, bool autenticadoEnLinea)
  Future<(UsuarioSistema, bool)> iniciarSesion(
    String login,
    String credencial, {
    bool permitirRed = true,
  }) async {
    final loginClean = login.trim().toLowerCase().replaceAll(' ', '');
    final credClean = credencial.trim();

    if (permitirRed) {
      final servidorOk = await api.verificarSaludServidor();
      if (servidorOk) {
        // Si había un BOOTSTRAP_INICIAL pendiente antes de este login, subirlo primero
        await _procesarBootstrapPendienteSiExiste();

        try {
          final (token, refreshToken, user) = await api.login(
            identificadorAcceso: loginClean,
            credencial: credClean,
          );
          await _upsertCuentaLocal(user, credencialPlana: credClean);
          await tokenStore.guardarTokens(
            accessToken: token,
            refreshToken: refreshToken,
          );
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_kUserJson, jsonEncode(user.toJson()));

          await sincronizarColaFifo();
          await sincronizarCacheDesdeServidor();
          if (user.rol == RolUsuario.administrador) {
            try {
              final remotos = await api.listarUsuarios();
              await _fusionarDirectorioRemotoConLocal(remotos);
            } catch (_) {}
          }
          return (user, true);
        } on ApiException catch (e) {
          // Si el usuario fue creado en local aún no sincronizado, verificamos en caché local
          if (e.statusCode != 401) rethrow;
        } catch (_) {
          // Si la red cayó justo durante el login, pasamos a validación local
        }
      }
    }

    // Validación Offline contra SQLite local (PBKDF2-HMAC-SHA256)
    final cuentas = await leerCuentasLocales();
    final encontrada = cuentas.where(
      (c) => c.usuario.identificadorAcceso.toLowerCase() == loginClean,
    );

    if (encontrada.isEmpty) {
      throw const ApiException(
        'Usuario o contraseña incorrectos (sin coincidencia en este dispositivo).',
      );
    }

    final cuenta = encontrada.first;
    if (!cuenta.usuario.activo) {
      throw const ApiException(
        'Acceso denegado: tu cuenta fue suspendida por el Administrador.',
      );
    }

    if (!verificarCredencialOffline(
      loginClean,
      credClean,
      cuenta.credencialHashOffline,
    )) {
      throw const ApiException('Usuario o contraseña incorrectos.');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserJson, jsonEncode(cuenta.usuario.toJson()));

    return (cuenta.usuario, false);
  }

  Future<void> cerrarSesion() async {
    api.clearTokens();
    await tokenStore.limpiarTokens();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kUserJson);
    await prefs.remove(_kLegacyJwtToken);
    await prefs.remove(_kLegacySyncLogin);
    await prefs.remove(_kLegacySyncCred);
  }

  // --- Operaciones Local-First con Encolamiento Automático ---

  Future<OperacionColaCampo> encolarOperacionPendiente({
    required String tipoOperacion,
    required String endpointDestino,
    required Map<String, dynamic> payload,
  }) async {
    final op = OperacionColaCampo(
      claveEnvioOrigen: _uuid.v4(),
      tipoOperacion: tipoOperacion,
      endpointDestino: endpointDestino,
      payload: payload,
      fechaHoraCapturaIso: DateTime.now().toIso8601String(),
    );
    await localDb.encolarOperacionCampo(op);
    _colaFifo.addLast(op);
    return op;
  }

  Future<bool> guardarParametrosFincaLocalYRemoto(
    ConfiguracionFinca nuevaCfg, {
    required bool permitirRed,
  }) async {
    await localDb.guardarReferenciaJson('PARAMETROS_CAMPO', nuevaCfg.toJson());
    await encolarOperacionPendiente(
      tipoOperacion: 'CONFIGURACION',
      endpointDestino: '/api/v1/configuracion',
      payload: nuevaCfg.toJson(),
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return true;
    }
    return false;
  }

  Future<bool> agregarRazaLocalYRemota(
    String nombreRaza, {
    required bool permitirRed,
  }) async {
    final limpio = nombreRaza.trim();
    final actuales = await leerRazasCacheadas();
    final yaExiste = actuales.any(
      (r) => r.nombreRaza.toLowerCase() == limpio.toLowerCase(),
    );
    if (!yaExiste) {
      final slug = limpio
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-|-$'), '');
      final nueva = RazaBovina(
        idRaza: slug.isEmpty ? 'raza-${_uuid.v4().substring(0, 6)}' : slug,
        nombreRaza: limpio,
        esPersonalizada: true,
      );
      actuales.add(nueva);
      await localDb.guardarReferenciaJson(
        'CATALOGO_RAZAS',
        actuales.map((r) => r.toJson()).toList(),
      );
    }

    await encolarOperacionPendiente(
      tipoOperacion: 'CREAR_RAZA',
      endpointDestino: '/api/v1/razas',
      payload: {'nombre_raza': limpio},
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return true;
    }
    return false;
  }

  Future<bool> crearUsuarioLocalYRemoto({
    required String nombreCompleto,
    required String cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String credencial,
    required RolUsuario rol,
    required bool permitirRed,
  }) async {
    final loginClean =
        identificadorAcceso.trim().toLowerCase().replaceAll(' ', '');
    if (loginClean.length < 3) {
      throw const ApiException(
        'El nombre de usuario debe tener al menos 3 caracteres.',
      );
    }
    final cuentas = await leerCuentasLocales();
    if (cuentas.any(
      (c) => c.usuario.identificadorAcceso.toLowerCase() == loginClean,
    )) {
      throw ApiException(
        'El usuario "@$loginClean" ya existe en esta finca.',
        statusCode: 409,
      );
    }

    if (permitirRed && await api.verificarSaludServidor()) {
      final (disponible, msgDisp) =
          await api.verificarDisponibilidadUsuario(loginClean);
      if (!disponible) {
        throw ApiException(msgDisp, statusCode: 409);
      }
    }

    final nuevoId = 'usr-${_uuid.v4()}';
    final nuevoUsuario = UsuarioSistema(
      idUsuario: nuevoId,
      nombreCompleto: nombreCompleto.trim(),
      cedulaTelefono:
          cedulaTelefono.trim().isEmpty ? null : cedulaTelefono.trim(),
      cargoFinca: cargoFinca.trim(),
      identificadorAcceso: loginClean,
      rol: rol,
      activo: true,
    );

    await _upsertCuentaLocal(nuevoUsuario, credencialPlana: credencial);
    await encolarOperacionPendiente(
      tipoOperacion: 'CREAR_USUARIO',
      endpointDestino: '/api/v1/usuarios',
      payload: {
        'id_usuario': nuevoId,
        'nombre_completo': nuevoUsuario.nombreCompleto,
        'cedula_telefono': nuevoUsuario.cedulaTelefono ?? '',
        'cargo_finca': nuevoUsuario.cargoFinca,
        'identificador_acceso': loginClean,
        'credencial': credencial.trim(),
        'rol': rol.apiValue,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return true;
    }
    return false;
  }

  Future<bool> cambiarPinUsuarioLocalYRemoto({
    required String idUsuario,
    required String nuevoPin,
    required bool permitirRed,
  }) async {
    final cuentas = await leerCuentasLocales();
    final idx = cuentas.indexWhere((c) => c.usuario.idUsuario == idUsuario);
    if (idx >= 0) {
      final u = cuentas[idx].usuario;
      cuentas[idx] = cuentas[idx].copyWith(
        credencialHashOffline:
            calcularHashOffline(u.identificadorAcceso, nuevoPin),
      );
      await _guardarCuentasLocales(cuentas);
    }

    await encolarOperacionPendiente(
      tipoOperacion: 'ACTUALIZAR_USUARIO',
      endpointDestino: '/api/v1/usuarios/$idUsuario',
      payload: {
        'id_usuario': idUsuario,
        'nueva_credencial': nuevoPin.trim(),
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return true;
    }
    return false;
  }

  Future<bool> cambiarEstadoUsuarioLocalYRemoto({
    required String idUsuario,
    required bool activo,
    required bool permitirRed,
  }) async {
    final cuentas = await leerCuentasLocales();
    final idx = cuentas.indexWhere((c) => c.usuario.idUsuario == idUsuario);
    if (idx >= 0) {
      cuentas[idx] = cuentas[idx].copyWith(
        usuario: cuentas[idx].usuario.copyWith(activo: activo),
      );
      await _guardarCuentasLocales(cuentas);
    }

    await encolarOperacionPendiente(
      tipoOperacion: 'ESTADO_USUARIO',
      endpointDestino: '/api/v1/usuarios/$idUsuario/estado',
      payload: {
        'id_usuario': idUsuario,
        'activo': activo,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return true;
    }
    return false;
  }

  // --- Motor de Sincronización Automática e Idempotente hacia SQLite Cloud ---

  Future<void> _procesarBootstrapPendienteSiExiste() async {
    final items = _colaFifo
        .where((op) => op.tipoOperacion == 'BOOTSTRAP_INICIAL')
        .toList();
    if (items.isEmpty) return;

    for (final op in items) {
      final p = op.payload;
      final cfg = ConfiguracionFinca.fromJson(
        (p['configuracion'] as Map<String, dynamic>?) ?? {},
      );
      final millis =
          DateTime.tryParse(op.fechaHoraCapturaIso)?.millisecondsSinceEpoch;
      final (token, refreshToken, _, _) = await api.bootstrapInicial(
        idUsuario: p['id_usuario']?.toString(),
        nombreCompleto: p['nombre_completo']?.toString() ?? 'Administrador',
        cedulaTelefono: p['cedula_telefono']?.toString(),
        cargoFinca: p['cargo_finca']?.toString() ?? 'Administrador General',
        identificadorAcceso: p['identificador_acceso']?.toString() ?? 'admin',
        credencial: p['credencial']?.toString() ?? '',
        configuracion: cfg,
        origenConectividad: 'OFFLINE_SINCRONIZADO',
        fechaHoraCampo: millis,
      );
      await tokenStore.guardarTokens(
        accessToken: token,
        refreshToken: refreshToken,
      );
      await localDb.eliminarDeCola(op.claveEnvioOrigen);
    }

    final restantes = await localDb.leerColaPendienteFifo();
    _colaFifo
      ..clear()
      ..addAll(restantes);
  }

  Future<void> _asegurarTokenValidoParaSincronizar() async {
    if (api.jwtToken != null && api.jwtToken!.isNotEmpty) return;
    final savedAccess = await tokenStore.leerAccessToken();
    final savedRefresh = await tokenStore.leerRefreshToken();
    if (savedAccess != null && savedAccess.isNotEmpty) {
      api.setToken(savedAccess, refreshToken: savedRefresh);
      return;
    }
    if (savedRefresh != null && savedRefresh.isNotEmpty) {
      try {
        final (newAccess, newRefresh, _) =
            await api.renovarSesionConRefreshToken(savedRefresh);
        await tokenStore.guardarTokens(
          accessToken: newAccess,
          refreshToken: newRefresh,
        );
      } catch (_) {}
    }
  }

  Future<(LoteFinca, bool)> crearLoteLocalYRemoto({
    required String nombreLote,
    String tipoLote = 'General',
    String? descripcion,
    required bool permitirRed,
  }) async {
    final limpio = nombreLote.trim();
    if (limpio.isEmpty) {
      throw const ApiException('Ingresa un nombre para el lote o potrero.');
    }
    final actuales = await leerLotesCacheados();
    final existente = actuales.where(
      (l) => l.nombreLote.toLowerCase() == limpio.toLowerCase(),
    );
    if (existente.isNotEmpty) {
      return (existente.first, false);
    }

    final nuevo = LoteFinca(
      idLote: 'lot-${_uuid.v4().substring(0, 12)}',
      nombreLote: limpio,
      tipoLote: tipoLote.trim().isEmpty ? 'General' : tipoLote.trim(),
      descripcion:
          (descripcion != null && descripcion.trim().isNotEmpty)
              ? descripcion.trim()
              : null,
      activo: true,
      cantidadAnimales: 0,
    );
    actuales.add(nuevo);
    await guardarLotesCache(actuales);

    await encolarOperacionPendiente(
      tipoOperacion: 'CREAR_LOTE',
      endpointDestino: '/api/v1/lotes',
      payload: {
        'id_lote': nuevo.idLote,
        'nombre_lote': nuevo.nombreLote,
        'tipo_lote': nuevo.tipoLote,
        'descripcion': nuevo.descripcion,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (nuevo, true);
    }
    return (nuevo, false);
  }

  Future<bool> asignarLoteAnimalLocalYRemoto({
    required AnimalCache animal,
    LoteFinca? loteDestino,
    required bool permitirRed,
  }) async {
    final actual = _mapaPadronPorNumero[animal.numeroIdentificador] ?? animal;
    final actualizado = actual.copyWith(
      idLote: loteDestino?.idLote,
      nombreLote: loteDestino?.nombreLote,
      limpiarLote: loteDestino == null,
    );
    await localDb.insertarOActualizarAnimalCache(actualizado);
    _mapaPadronPorNumero[actualizado.numeroIdentificador] = actualizado;

    await encolarOperacionPendiente(
      tipoOperacion: 'ASIGNAR_LOTE_ANIMAL',
      endpointDestino: '/api/v1/animales/${actual.idAnimal}/lote',
      payload: {
        'id_animal': actual.idAnimal,
        'numero_identificador': actual.numeroIdentificador,
        'id_lote': loteDestino?.idLote,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return true;
    }
    return false;
  }

  Future<(ToroInseminacion, bool)> crearToroIaLocalYRemoto({
    required String codigoPajuela,
    required String nombreToro,
    required String raza,
    String? procedencia,
    int? dosisDisponibles,
    required bool permitirRed,
  }) async {
    final codClean = codigoPajuela.trim();
    final nomClean = nombreToro.trim();
    final razaClean = raza.trim();
    if (codClean.isEmpty || nomClean.isEmpty || razaClean.isEmpty) {
      throw const ApiException(
        'Completa código de pajuela, nombre del toro y raza.',
      );
    }
    final actuales = await leerTorosIaCacheados();
    if (actuales.any(
      (t) => t.codigoPajuela.toLowerCase() == codClean.toLowerCase(),
    )) {
      throw ApiException(
        'El código de pajuela "$codClean" ya está registrado.',
        statusCode: 409,
      );
    }

    final nuevo = ToroInseminacion(
      idToroIa: 'tia-${_uuid.v4().substring(0, 12)}',
      codigoPajuela: codClean,
      nombreToro: nomClean,
      raza: razaClean,
      procedencia:
          (procedencia != null && procedencia.trim().isNotEmpty)
              ? procedencia.trim()
              : null,
      dosisDisponibles: dosisDisponibles,
      activo: true,
    );
    actuales.add(nuevo);
    await guardarTorosIaCache(actuales);

    await encolarOperacionPendiente(
      tipoOperacion: 'CREAR_TORO_IA',
      endpointDestino: '/api/v1/toros-inseminacion',
      payload: {
        'id_toro_ia': nuevo.idToroIa,
        'codigo_pajuela': nuevo.codigoPajuela,
        'nombre_toro': nuevo.nombreToro,
        'raza': nuevo.raza,
        'procedencia': nuevo.procedencia,
        'dosis_disponibles': nuevo.dosisDisponibles,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (nuevo, true);
    }
    return (nuevo, false);
  }

  Future<
      (
        ConfiguracionFinca,
        List<RazaBovina>,
        List<LoteFinca>,
        List<ToroInseminacion>,
      )> sincronizarCacheDesdeServidor() async {
    await _asegurarTokenValidoParaSincronizar();
    final (cfg, razas, padron, lotes, torosIa) =
        await api.descargarPadronCampo();
    await localDb.guardarPadronActivo(padron);
    await localDb.guardarReferenciaJson('PARAMETROS_CAMPO', cfg.toJson());
    await localDb.guardarReferenciaJson(
      'CATALOGO_RAZAS',
      razas.map((r) => r.toJson()).toList(),
    );
    await guardarLotesCache(lotes);
    await guardarTorosIaCache(torosIa);
    _reconstruirIndicesEnMemoria(padron);
    return (cfg, razas, lotes, torosIa);
  }

  /// Sincroniza en orden FIFO tanto operaciones administrativas offline como capturas de campo.
  Future<int> sincronizarColaFifo() async {
    if (_colaFifo.isEmpty) return 0;

    int subidos = 0;
    final antes = _colaFifo.length;
    await _procesarBootstrapPendienteSiExiste();
    subidos += (antes - _colaFifo.length);

    if (_colaFifo.isEmpty) {
      await sincronizarCacheDesdeServidor();
      return subidos;
    }

    await _asegurarTokenValidoParaSincronizar();

    final copia = _colaFifo.toList();
    final operacionesCampo = <OperacionColaCampo>[];

    for (final op in copia) {
      try {
        switch (op.tipoOperacion) {
          case 'CONFIGURACION':
            await api.guardarConfiguracion(
              ConfiguracionFinca.fromJson(op.payload),
            );
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'CREAR_RAZA':
            await api.crearRaza(op.payload['nombre_raza']?.toString() ?? '');
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'CREAR_USUARIO':
            try {
              await api.crearUsuario(
                idUsuario: op.payload['id_usuario']?.toString(),
                nombreCompleto:
                    op.payload['nombre_completo']?.toString() ?? '',
                cedulaTelefono:
                    op.payload['cedula_telefono']?.toString() ?? '',
                cargoFinca: op.payload['cargo_finca']?.toString() ?? '',
                identificadorAcceso:
                    op.payload['identificador_acceso']?.toString() ?? '',
                credencial: op.payload['credencial']?.toString() ?? '',
                rol: RolUsuario.fromApi(
                  op.payload['rol']?.toString() ?? 'OPERADOR',
                ),
              );
            } on ApiException catch (e) {
              // 409 significa que ya había sido creado previamente (idempotencia)
              if (e.statusCode != 409) rethrow;
            }
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'ACTUALIZAR_USUARIO':
            await api.cambiarPinUsuario(
              idUsuario: op.payload['id_usuario']?.toString() ?? '',
              nuevoPin: op.payload['nueva_credencial']?.toString() ?? '',
            );
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'ESTADO_USUARIO':
            await api.cambiarEstadoUsuario(
              idUsuario: op.payload['id_usuario']?.toString() ?? '',
              activo: op.payload['activo'] == true,
            );
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'CREAR_LOTE':
            try {
              await api.crearLote(
                idLote: op.payload['id_lote']?.toString(),
                nombreLote: op.payload['nombre_lote']?.toString() ?? '',
                tipoLote: op.payload['tipo_lote']?.toString() ?? 'General',
                descripcion: op.payload['descripcion']?.toString(),
              );
            } on ApiException catch (e) {
              if (e.statusCode != 409) rethrow;
            }
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'ASIGNAR_LOTE_ANIMAL':
            await api.asignarLoteAnimal(
              idAnimal: op.payload['id_animal']?.toString() ??
                  op.payload['numero_identificador']?.toString() ??
                  '',
              idLote: op.payload['id_lote']?.toString(),
            );
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'CREAR_TORO_IA':
            try {
              await api.crearToroInseminacion(
                idToroIa: op.payload['id_toro_ia']?.toString(),
                codigoPajuela: op.payload['codigo_pajuela']?.toString() ?? '',
                nombreToro: op.payload['nombre_toro']?.toString() ?? '',
                raza: op.payload['raza']?.toString() ?? '',
                procedencia: op.payload['procedencia']?.toString(),
                dosisDisponibles:
                    (op.payload['dosis_disponibles'] as num?)?.toInt(),
              );
            } on ApiException catch (e) {
              if (e.statusCode != 409) rethrow;
            }
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'CREAR_ANIMAL':
            try {
              await api.crearAnimalManual(
                idAnimal: op.payload['id_animal']?.toString(),
                numeroIdentificador:
                    op.payload['numero_identificador']?.toString() ?? '',
                hierro: op.payload['hierro']?.toString() ?? '',
                nombreAlias: op.payload['nombre_alias']?.toString() ?? '',
                sexo: op.payload['sexo']?.toString() ?? 'Hembra',
                fechaNacimiento: op.payload['fecha_nacimiento']?.toString(),
                idRaza: op.payload['id_raza']?.toString() ?? '',
                idLote: op.payload['id_lote']?.toString(),
                proposito:
                    op.payload['proposito']?.toString() ?? 'Doble Propósito',
                condicionFisiologica:
                    op.payload['condicion_fisiologica']?.toString() ?? '',
                estaPrenada: op.payload['esta_prenada'] == true,
                fechaUltimoServicio:
                    op.payload['fecha_ultimo_servicio']?.toString(),
                tipoServicioActual:
                    op.payload['tipo_servicio_actual']?.toString(),
                numeroPadroteServicio:
                    op.payload['numero_padrote_servicio']?.toString(),
                idToroInseminacionActual:
                    op.payload['id_toro_inseminacion_actual']?.toString(),
                fechaUltimoParto: op.payload['fecha_ultimo_parto']?.toString(),
                numeroMadre: op.payload['numero_madre']?.toString(),
                numeroPadre: op.payload['numero_padre']?.toString(),
                pesoActualKg:
                    (op.payload['peso_actual_kg'] as num?)?.toDouble() ?? 0.0,
              );
            } on ApiException catch (e) {
              if (e.statusCode != 409) rethrow;
            }
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'VENTA_CANAL':
            try {
              await api.registrarVentaCanal(
                idAnimal: op.payload['id_animal']?.toString() ?? '',
                numeroIdentificador:
                    op.payload['numero_identificador']?.toString() ?? '',
                fechaBeneficio:
                    op.payload['fecha_beneficio']?.toString() ?? '',
                pesoVivoKg:
                    (op.payload['peso_vivo_kg'] as num?)?.toDouble() ?? 0.0,
                rendimientoCanalPct:
                    (op.payload['rendimiento_canal_pct'] as num?)?.toDouble() ??
                        53.0,
                precioKg: (op.payload['precio_kg'] as num?)?.toDouble() ?? 0.0,
                compradorMatadero:
                    op.payload['comprador_matadero']?.toString() ?? '',
              );
            } on ApiException catch (e) {
              if (e.statusCode != 404) rethrow;
            }
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'BAJA_MUERTE':
            try {
              await api.registrarFallecimientoAnimal(
                idAnimal: op.payload['id_animal']?.toString() ??
                    op.payload['numero_identificador']?.toString() ??
                    '',
                fechaFallecimiento:
                    op.payload['fecha_fallecimiento']?.toString() ?? '',
                causa: op.payload['causa']?.toString() ?? 'No especificada',
                observaciones: op.payload['observaciones']?.toString(),
              );
            } on ApiException catch (e) {
              if (e.statusCode != 404) rethrow;
            }
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'VENTA_LECHE':
            await api.registrarVentaLeche(
              fechaDespacho: op.payload['fecha_despacho']?.toString() ?? '',
              litrosVendidos:
                  (op.payload['litros_vendidos'] as num?)?.toDouble() ?? 0.0,
              precioUnitarioLitro:
                  (op.payload['precio_unitario_litro'] as num?)?.toDouble() ??
                      0.0,
              compradorDestino:
                  op.payload['comprador_destino']?.toString() ?? '',
            );
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'TRANSACCION_FINANCIERA':
            await api.registrarTransaccionFinanciera(
              tipoMovimiento:
                  op.payload['tipo_movimiento']?.toString() ?? 'Egreso',
              categoria: op.payload['categoria']?.toString() ?? 'Otros Egresos',
              monto: (op.payload['monto'] as num?)?.toDouble() ?? 0.0,
              fechaTransaccion:
                  op.payload['fecha_transaccion']?.toString() ?? '',
              descripcion: op.payload['descripcion']?.toString() ?? '',
            );
            await localDb.eliminarDeCola(op.claveEnvioOrigen);
            subidos++;
          case 'ORDENO':
          case 'PESAJE':
          case 'SANIDAD':
          case 'REPRODUCCION':
            operacionesCampo.add(op);
          default:
            break;
        }
      } catch (_) {
        // Conserva en cola para el próximo intento cuando haya estabilidad de red
      }
    }

    // Si el access token expiró, renovarlo de forma segura usando el Refresh Token (MEJ-02)
    if (operacionesCampo.isNotEmpty) {
      Future<List<Map<String, dynamic>>> enviarLote() =>
          api.sincronizarColaLote(operacionesCampo);

      List<Map<String, dynamic>> resultados;
      try {
        resultados = await enviarLote();
      } on ApiException catch (e) {
        if (e.statusCode == 401) {
          final refresh = await tokenStore.leerRefreshToken();
          if (refresh != null && refresh.isNotEmpty) {
            final (newAccess, newRefresh, _) =
                await api.renovarSesionConRefreshToken(refresh);
            await tokenStore.guardarTokens(
              accessToken: newAccess,
              refreshToken: newRefresh,
            );
            resultados = await enviarLote();
          } else {
            rethrow;
          }
        } else {
          rethrow;
        }
      }
      for (final r in resultados) {
        if (r['estado'] == 'SINCRONIZADO') {
          final clave = r['clave_envio_origen']?.toString() ?? '';
          await localDb.eliminarDeCola(clave);
          subidos++;
        }
      }
    }

    final restantes = await localDb.leerColaPendienteFifo();
    _colaFifo
      ..clear()
      ..addAll(restantes);

    try {
      await sincronizarCacheDesdeServidor();
    } catch (_) {}

    return subidos;
  }

  Future<void> guardarResumenAdminCache(ResumenEjecutivoAdmin resumen) async {
    await localDb.guardarReferenciaJson(
      'RESUMEN_ADMIN_CACHE',
      resumen.toJson(),
    );
  }

  // --- Operaciones del Módulo 2: Censo Bovino, Hoja de Vida y Venta en Canal ---

  Future<(AnimalCache, bool)> crearAnimalLocalYRemoto({
    required String numeroIdentificador,
    required String hierro,
    required String nombreAlias,
    required String sexo,
    String? fechaNacimiento,
    required RazaBovina raza,
    LoteFinca? lote,
    required String proposito,
    required String condicionFisiologica,
    required bool estaPrenada,
    String? fechaUltimoServicio,
    String? tipoServicioActual,
    AnimalCache? padroteServicio,
    ToroInseminacion? toroInseminacion,
    String? fechaUltimoParto,
    String? numeroMadre,
    String? numeroPadre,
    required double pesoActualKg,
    required bool permitirRed,
  }) async {
    final numClean = numeroIdentificador.trim().replaceAll('#', '');
    if (numClean.isEmpty) {
      throw const ApiException('Ingresa el Número Identificador del animal.');
    }

    final duplicado = _mapaPadronPorNumero[numClean];
    if (duplicado != null) {
      throw ApiException(
        'El N° Identificador #$numClean ya está en uso en el rebaño activo${duplicado.nombreAlias.isNotEmpty ? ' por "${duplicado.nombreAlias}"' : ''}.',
      );
    }

    final madreClean = numeroMadre?.trim().replaceAll('#', '');
    final padreClean = numeroPadre?.trim().replaceAll('#', '');
    if ((madreClean != null && madreClean == numClean) ||
        (padreClean != null && padreClean == numClean)) {
      throw const ApiException(
        'Un animal no puede tener su propio N° Identificador como Madre o Padre.',
      );
    }

    final cfg = await leerConfiguracionCacheada();
    final hierroFinal = hierro.trim().isEmpty
        ? (cfg.hierroOficial.isEmpty ? 'Hierro Oficial' : cfg.hierroOficial)
        : hierro.trim();
    final condNorm = ReglasZootecnicas.normalizarCondicion(condicionFisiologica);
    final prenadaNormalizada = ReglasZootecnicas.normalizarPrenez(
      sexo: sexo,
      condicion: condNorm,
      valorSolicitado: estaPrenada,
    );

    final fechaNacClean = (fechaNacimiento != null &&
            fechaNacimiento.trim().length >= 10)
        ? fechaNacimiento.trim().substring(0, 10)
        : null;
    final fechaSrvClean = (prenadaNormalizada &&
            fechaUltimoServicio != null &&
            fechaUltimoServicio.trim().length >= 10)
        ? fechaUltimoServicio.trim().substring(0, 10)
        : null;
    final tipoSrvClean = (prenadaNormalizada &&
            tipoServicioActual != null &&
            tipoServicioActual.trim().isNotEmpty)
        ? tipoServicioActual.trim()
        : null;
    final fechaPartoClean = (fechaUltimoParto != null &&
            fechaUltimoParto.trim().length >= 10)
        ? fechaUltimoParto.trim().substring(0, 10)
        : null;

    final idAnimal = 'ani-${_uuid.v4()}';
    final nuevo = AnimalCache(
      idAnimal: idAnimal,
      numeroIdentificador: numClean,
      hierro: hierroFinal,
      nombreAlias: nombreAlias.trim(),
      sexo: sexo,
      fechaNacimiento: fechaNacClean,
      idRaza: raza.idRaza,
      nombreRaza: raza.nombreRaza,
      idLote: lote?.idLote,
      nombreLote: lote?.nombreLote,
      proposito: proposito,
      condicionFisiologica: condNorm,
      estaPrenada: prenadaNormalizada,
      fechaUltimoServicio: fechaSrvClean,
      tipoServicioActual: tipoSrvClean,
      idPadroteActual: prenadaNormalizada ? padroteServicio?.idAnimal : null,
      numeroPadroteActual:
          prenadaNormalizada ? padroteServicio?.numeroIdentificador : null,
      nombrePadroteActual:
          prenadaNormalizada ? padroteServicio?.nombreAlias : null,
      idToroInseminacionActual:
          prenadaNormalizada ? toroInseminacion?.idToroIa : null,
      codigoToroIaActual:
          prenadaNormalizada ? toroInseminacion?.codigoPajuela : null,
      nombreToroIaActual:
          prenadaNormalizada ? toroInseminacion?.nombreToro : null,
      fechaUltimoParto: fechaPartoClean,
      ultimoPesoKg: pesoActualKg,
      numeroMadre: (madreClean != null && madreClean.isNotEmpty)
          ? madreClean
          : null,
      numeroPadre: (padreClean != null && padreClean.isNotEmpty)
          ? padreClean
          : null,
      enRetiroLeche: false,
      enRetiroCarne: false,
    );

    await localDb.insertarOActualizarAnimalCache(nuevo);
    _mapaPadronPorNumero[numClean] = nuevo;

    // Si se registró ya preñada con fecha de salto/IA, reflejar el evento inicial en historial local
    if (prenadaNormalizada && fechaSrvClean != null) {
      final (fParto, fSecado, _) =
          EventoReproductivoItem.proyectarFechasGestacion(
        fechaServicioIso: fechaSrvClean,
        diasGestacionRef: cfg.diasGestacionRef,
        diasAlertaSecado: cfg.diasAlertaSecado,
      );
      final evInicial = EventoReproductivoItem(
        idEventoReproductivo: 'rep-alta-$idAnimal',
        numeroHembra: numClean,
        nombreHembra: nuevo.nombreAlias,
        tipoEvento: 'Inseminación / Monta',
        tipoServicio: tipoSrvClean ?? 'Monta Natural',
        numeroMacho: padroteServicio?.numeroIdentificador,
        nombreMacho: padroteServicio?.nombreAlias,
        idToroInseminacion: toroInseminacion?.idToroIa,
        codigoToroIa: toroInseminacion?.codigoPajuela,
        nombreToroIa: toroInseminacion?.nombreToro,
        fechaEvento: fechaSrvClean,
        resultado: 'Preñada registrada al alta',
        fechaEstimadaParto: fParto,
        fechaAlertaSecado: fSecado,
        observaciones: 'Gestación registrada durante el alta en el censo.',
        pendienteSync: true,
      );
      final reproPrevios = await leerReproduccionCacheada();
      await guardarReproduccionCache([evInicial, ...reproPrevios]);
    }

    await encolarOperacionPendiente(
      tipoOperacion: 'CREAR_ANIMAL',
      endpointDestino: '/api/v1/animales',
      payload: {
        'id_animal': idAnimal,
        'numero_identificador': numClean,
        'hierro': hierroFinal,
        'nombre_alias': nuevo.nombreAlias,
        'sexo': sexo,
        'fecha_nacimiento': fechaNacClean,
        'id_raza': raza.idRaza,
        'id_lote': lote?.idLote,
        'proposito': proposito,
        'condicion_fisiologica': condNorm,
        'esta_prenada': prenadaNormalizada,
        'fecha_ultimo_servicio': fechaSrvClean,
        'tipo_servicio_actual': tipoSrvClean,
        'numero_padrote_servicio':
            prenadaNormalizada ? padroteServicio?.numeroIdentificador : null,
        'id_toro_inseminacion_actual':
            prenadaNormalizada ? toroInseminacion?.idToroIa : null,
        'fecha_ultimo_parto': fechaPartoClean,
        'numero_madre': nuevo.numeroMadre,
        'numero_padre': nuevo.numeroPadre,
        'peso_actual_kg': pesoActualKg,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (nuevo, true);
    }
    return (nuevo, false);
  }

  Future<HojaVidaAnimal> obtenerHojaVidaCompleta(
    AnimalCache base, {
    required bool permitirRed,
  }) async {
    if (permitirRed && await api.verificarSaludServidor()) {
      try {
        await _asegurarTokenValidoParaSincronizar();
        return await api.obtenerHojaVidaAnimal(base.idAnimal);
      } catch (_) {
        try {
          return await api.obtenerHojaVidaAnimal(base.numeroIdentificador);
        } catch (_) {}
      }
    }

    // Construcción completa en Modo Local (O(1) para genealogía + cachés de módulos)
    final actual = _mapaPadronPorNumero[base.numeroIdentificador] ?? base;
    final madre = actual.numeroMadre != null
        ? _mapaPadronPorNumero[actual.numeroMadre!]
        : null;
    final padre = actual.numeroPadre != null
        ? _mapaPadronPorNumero[actual.numeroPadre!]
        : null;

    final ordenosCache = await leerOrdenosCacheados();
    final pesajesCache = await leerPesajesCacheados();
    final sanidadCache = await leerSanidadCacheada();
    final reproCache = await leerReproduccionCacheada();

    final ordenosLocal = ordenosCache
        .where((o) => o.numeroIdentificador == actual.numeroIdentificador)
        .map((o) => o.toJson())
        .toList();
    final pesajesLocal = pesajesCache
        .where((p) => p.numeroIdentificador == actual.numeroIdentificador)
        .map((p) => p.toJson())
        .toList();
    final sanidadLocal = sanidadCache
        .where((s) => s.numeroIdentificador == actual.numeroIdentificador)
        .map((s) => s.toJson())
        .toList();
    final reproLocal = reproCache
        .where((r) => r.numeroHembra == actual.numeroIdentificador)
        .map((r) => r.toJson())
        .toList();

    return HojaVidaAnimal(
      animal: actual,
      nombreMadre: madre?.nombreAlias,
      nombrePadre: padre?.nombreAlias,
      historialOrdenos: ordenosLocal,
      historialPesajes: pesajesLocal,
      historialSanitario: sanidadLocal,
      historialReproductivo: reproLocal,
      desdeServidorEnVivo: false,
    );
  }

  Future<(VentaCanalRegistro, bool)> registrarVentaCanalLocalYRemota({
    required AnimalCache animal,
    required String fechaBeneficio,
    required double pesoVivoKg,
    required double rendimientoCanalPct,
    required double precioKg,
    required String compradorMatadero,
    required bool permitirRed,
  }) async {
    final fechaIso = fechaBeneficio.trim().substring(0, 10);
    if (animal.enRetiroCarne ||
        (animal.retiroCarneHasta != null &&
            animal.retiroCarneHasta!.isNotEmpty &&
            animal.retiroCarneHasta!.compareTo(fechaIso) >= 0)) {
      throw ApiException(
        'PROHIBIDO EL BENEFICIO SANITARIO: #${animal.numeroIdentificador} (${animal.nombreAlias}) tiene retiro de carne vigente hasta ${animal.retiroCarneHasta ?? "nuevo aviso"}.',
      );
    }

    final pesoCanal =
        double.parse((pesoVivoKg * (rendimientoCanalPct / 100.0)).toStringAsFixed(2));
    final montoTotal =
        double.parse((pesoVivoKg * precioKg).toStringAsFixed(2));

    final registro = VentaCanalRegistro(
      idVentaCanal: 'vca-${_uuid.v4()}',
      idAnimal: animal.idAnimal,
      idNumeroLiberado: animal.numeroIdentificador,
      nombreAlias: animal.nombreAlias,
      hierro: animal.hierro,
      fechaBeneficio: fechaIso,
      pesoVivoKg: pesoVivoKg,
      rendimientoCanalPct: rendimientoCanalPct,
      pesoCanalKg: pesoCanal,
      precioKg: precioKg,
      montoTotal: montoTotal,
      compradorMatadero: compradorMatadero.trim(),
    );

    // 1. Desincorpora del padrón activo y libera inmediatamente su N° Identificador en O(1)
    await localDb.eliminarAnimalDePadronActivo(animal.idAnimal);
    _mapaPadronPorNumero.remove(animal.numeroIdentificador);
    _retirosActivosSet.remove(animal.numeroIdentificador);

    // 2. Guarda en historial local de ventas en canal y acredita ingreso en caja local
    final previas = await leerVentasCanalCacheadas();
    final actualizadas = [registro, ...previas];
    await guardarVentasCanalCache(actualizadas);

    final finPrevias = await leerFinanzasCacheadas();
    await guardarFinanzasCache([
      TransaccionFinancieraItem(
        idTransaccion: 'trx-${_uuid.v4()}',
        tipoMovimiento: 'Ingreso',
        categoria: 'Venta de Ganado / Canal',
        monto: montoTotal,
        fechaTransaccion: fechaIso,
        descripcion:
            'Beneficio en canal de #${animal.numeroIdentificador} (${animal.nombreAlias}) • ${pesoVivoKg.toStringAsFixed(0)} kg -> ${registro.compradorMatadero}',
        pendienteSync: true,
      ),
      ...finPrevias,
    ]);

    // 3. Encola para sincronización FIFO con SQLite Cloud
    await encolarOperacionPendiente(
      tipoOperacion: 'VENTA_CANAL',
      endpointDestino: '/api/v1/ventas/canal',
      payload: {
        'id_animal': animal.idAnimal,
        'numero_identificador': animal.numeroIdentificador,
        'fecha_beneficio': fechaIso,
        'peso_vivo_kg': pesoVivoKg,
        'rendimiento_canal_pct': rendimientoCanalPct,
        'precio_kg': precioKg,
        'comprador_matadero': registro.compradorMatadero,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (registro, true);
    }
    return (registro, false);
  }

  Future<(RegistroMuerteAnimal, bool)> registrarFallecimientoLocalYRemoto({
    required AnimalCache animal,
    required String fechaFallecimientoIso,
    required String causa,
    String? observaciones,
    required bool permitirRed,
  }) async {
    final fIso = fechaFallecimientoIso.trim().length >= 10
        ? fechaFallecimientoIso.trim().substring(0, 10)
        : DateTime.now().toIso8601String().substring(0, 10);
    final causaClean = causa.trim().isEmpty ? 'No especificada' : causa.trim();
    final obsClean = (observaciones != null && observaciones.trim().isNotEmpty)
        ? observaciones.trim()
        : null;

    final registro = RegistroMuerteAnimal(
      idAnimal: animal.idAnimal,
      numeroIdentificador: animal.numeroIdentificador,
      nombreAlias: animal.nombreAlias,
      condicionFisiologica: animal.condicionFisiologica,
      nombreRaza: animal.nombreRaza,
      fechaFallecimiento: fIso,
      causa: causaClean,
      observaciones: obsClean,
      pendienteSync: true,
    );

    // 1. Retira inmediatamente del padrón activo y libera su N° Identificador
    await localDb.eliminarAnimalDePadronActivo(animal.idAnimal);
    _mapaPadronPorNumero.remove(animal.numeroIdentificador);
    _retirosActivosSet.remove(animal.numeroIdentificador);

    // 2. Guarda en historial local de bajas por fallecimiento
    final previas = await leerMuertesCacheadas();
    await guardarMuertesCache([registro, ...previas]);

    // 3. Encola para sincronización FIFO con el servidor
    await encolarOperacionPendiente(
      tipoOperacion: 'BAJA_MUERTE',
      endpointDestino: '/api/v1/animales/${animal.idAnimal}/fallecimiento',
      payload: {
        'id_animal': animal.idAnimal,
        'numero_identificador': animal.numeroIdentificador,
        'fecha_fallecimiento': fIso,
        'causa': causaClean,
        'observaciones': obsClean,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (registro, true);
    }
    return (registro, false);
  }

  // --- Operaciones del Sprint 3: Sanidad (Módulo 4) + Ordeño/Tanque y Pesaje/GDP (Módulo 3) ---

  Future<(List<EventoSanitarioItem>, bool)> registrarSanidadLocalYRemota({
    required List<AnimalCache> animalesTratados,
    required String tipoEvento,
    required String productoUsado,
    required int diasRetiroLeche,
    required int diasRetiroCarne,
    required String fechaAplicacionIso,
    String? dosisVia,
    String? responsableSanitario,
    required bool permitirRed,
  }) async {
    if (animalesTratados.isEmpty) {
      throw const ApiException('Selecciona al menos un animal para el evento sanitario.');
    }

    final fechaBase = DateTime.tryParse(fechaAplicacionIso.substring(0, 10)) ??
        DateTime.now();
    final fApIso = fechaBase.toIso8601String().substring(0, 10);
    final fFinLeche = fechaBase
        .add(Duration(days: diasRetiroLeche))
        .toIso8601String()
        .substring(0, 10);
    final fFinCarne = fechaBase
        .add(Duration(days: diasRetiroCarne))
        .toIso8601String()
        .substring(0, 10);
    final hoyIso = DateTime.now().toIso8601String().substring(0, 10);

    final creados = <EventoSanitarioItem>[];
    final idEv = 'san-${_uuid.v4()}';

    for (final a in animalesTratados) {
      final nuevoFinLeche = diasRetiroLeche > 0
          ? ((a.retiroLecheHasta != null &&
                  a.retiroLecheHasta!.compareTo(fFinLeche) > 0)
              ? a.retiroLecheHasta!
              : fFinLeche)
          : a.retiroLecheHasta;
      final nuevoFinCarne = diasRetiroCarne > 0
          ? ((a.retiroCarneHasta != null &&
                  a.retiroCarneHasta!.compareTo(fFinCarne) > 0)
              ? a.retiroCarneHasta!
              : fFinCarne)
          : a.retiroCarneHasta;

      final actLeche =
          nuevoFinLeche != null && nuevoFinLeche.compareTo(hoyIso) >= 0;
      final actCarne =
          nuevoFinCarne != null && nuevoFinCarne.compareTo(hoyIso) >= 0;

      final actualizado = a.copyWith(
        retiroLecheHasta: nuevoFinLeche,
        retiroCarneHasta: nuevoFinCarne,
        enRetiroLeche: actLeche,
        enRetiroCarne: actCarne,
      );

      await localDb.insertarOActualizarAnimalCache(actualizado);
      _mapaPadronPorNumero[actualizado.numeroIdentificador] = actualizado;
      if (actualizado.tieneRetiroActivo) {
        _retirosActivosSet.add(actualizado.numeroIdentificador);
      }

      creados.add(
        EventoSanitarioItem(
          idEventoSanitario: idEv,
          numeroIdentificador: a.numeroIdentificador,
          nombreAlias: a.nombreAlias,
          tipoEvento: tipoEvento,
          productoUsado: productoUsado.trim(),
          diasRetiroLeche: diasRetiroLeche,
          diasRetiroCarne: diasRetiroCarne,
          fechaAplicacion: fApIso,
          fechaFinRetiroLeche: fFinLeche,
          fechaFinRetiroCarne: fFinCarne,
          dosisVia: dosisVia?.trim(),
          responsableSanitario: responsableSanitario?.trim(),
          pendienteSync: true,
        ),
      );
    }

    final previos = await leerSanidadCacheada();
    await guardarSanidadCache([...creados, ...previos]);

    await encolarOperacionPendiente(
      tipoOperacion: 'SANIDAD',
      endpointDestino: '/api/v1/campo/sanidad',
      payload: {
        'ids_animales':
            animalesTratados.map((a) => a.numeroIdentificador).toList(),
        'tipo_evento': tipoEvento,
        'producto_usado': productoUsado.trim(),
        'dias_retiro_leche': diasRetiroLeche,
        'dias_retiro_carne': diasRetiroCarne,
        'fecha_aplicacion': fApIso,
        'dosis_via': (dosisVia != null && dosisVia.trim().isNotEmpty)
            ? dosisVia.trim()
            : null,
        'responsable_sanitario': (responsableSanitario != null &&
                responsableSanitario.trim().isNotEmpty)
            ? responsableSanitario.trim()
            : null,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (creados, true);
    }
    return (creados, false);
  }

  Future<(RegistroOrdenoItem, bool)> registrarOrdenoIndividualLocalYRemoto({
    required AnimalCache animal,
    required String jornada,
    required double cantidadLitros,
    String? nombreAutor,
    required bool permitirRed,
  }) async {
    final actual =
        _mapaPadronPorNumero[animal.numeroIdentificador] ?? animal;
    final hoyIso = DateTime.now().toIso8601String();
    final fechaCorta = hoyIso.substring(0, 10);
    final enRetiroLeche = actual.enRetiroLeche ||
        (actual.retiroLecheHasta != null &&
            actual.retiroLecheHasta!.isNotEmpty &&
            actual.retiroLecheHasta!.compareTo(fechaCorta) >= 0);

    final item = RegistroOrdenoItem(
      idOrdeno: 'ord-${_uuid.v4()}',
      numeroIdentificador: actual.numeroIdentificador,
      nombreAlias: actual.nombreAlias,
      fechaHora: hoyIso,
      jornada: jornada,
      cantidadLitros: cantidadLitros,
      esDescarte: enRetiroLeche,
      nombreUsuario: nombreAutor,
      pendienteSync: true,
    );

    if (!enRetiroLeche) {
      final stockPrevio = await leerLitrosTanqueCache() ??
          (await leerResumenAdminCacheado())?.lecheEnTanqueLitros ??
          0.0;
      await guardarLitrosTanqueCache(stockPrevio + cantidadLitros);
    }

    final previos = await leerOrdenosCacheados();
    await guardarOrdenosCache([item, ...previos]);

    await encolarOperacionPendiente(
      tipoOperacion: 'ORDENO',
      endpointDestino: '/api/v1/campo/ordenos',
      payload: {
        'numero_identificador': actual.numeroIdentificador,
        'fecha_hora': hoyIso,
        'jornada': jornada,
        'cantidad_litros': cantidadLitros,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (item, true);
    }
    return (item, false);
  }

  Future<(int, double, double, bool)> registrarOrdenoLoteLocalYRemoto({
    required Map<AnimalCache, double> litrosPorVaca,
    required String jornada,
    String? nombreAutor,
    required bool permitirRed,
  }) async {
    int procesadas = 0;
    double litrosAptos = 0.0;
    double litrosDescarte = 0.0;
    final hoyIso = DateTime.now().toIso8601String();
    final fechaCorta = hoyIso.substring(0, 10);
    final nuevosItems = <RegistroOrdenoItem>[];

    for (final entry in litrosPorVaca.entries) {
      final litros = entry.value;
      if (litros <= 0) continue;
      final actual =
          _mapaPadronPorNumero[entry.key.numeroIdentificador] ?? entry.key;
      final enRetiro = actual.enRetiroLeche ||
          (actual.retiroLecheHasta != null &&
              actual.retiroLecheHasta!.isNotEmpty &&
              actual.retiroLecheHasta!.compareTo(fechaCorta) >= 0);

      nuevosItems.add(
        RegistroOrdenoItem(
          idOrdeno: 'ord-${_uuid.v4()}',
          numeroIdentificador: actual.numeroIdentificador,
          nombreAlias: actual.nombreAlias,
          fechaHora: hoyIso,
          jornada: jornada,
          cantidadLitros: litros,
          esDescarte: enRetiro,
          nombreUsuario: nombreAutor,
          pendienteSync: true,
        ),
      );

      if (enRetiro) {
        litrosDescarte += litros;
      } else {
        litrosAptos += litros;
      }
      procesadas++;

      await encolarOperacionPendiente(
        tipoOperacion: 'ORDENO',
        endpointDestino: '/api/v1/campo/ordenos',
        payload: {
          'numero_identificador': actual.numeroIdentificador,
          'fecha_hora': hoyIso,
          'jornada': jornada,
          'cantidad_litros': litros,
        },
      );
    }

    if (procesadas == 0) {
      throw const ApiException(
        'Ingresa los litros de al menos una vaca en la planilla.',
      );
    }

    if (litrosAptos > 0) {
      final stockPrevio = await leerLitrosTanqueCache() ??
          (await leerResumenAdminCacheado())?.lecheEnTanqueLitros ??
          0.0;
      await guardarLitrosTanqueCache(stockPrevio + litrosAptos);
    }

    final previos = await leerOrdenosCacheados();
    await guardarOrdenosCache([...nuevosItems, ...previos]);

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (procesadas, litrosAptos, litrosDescarte, true);
    }
    return (procesadas, litrosAptos, litrosDescarte, false);
  }

  Future<(VentaLecheRegistro, bool)> registrarVentaLecheLocalYRemota({
    required String fechaDespachoIso,
    required double litrosVendidos,
    required double precioUnitarioLitro,
    required String compradorDestino,
    required bool permitirRed,
  }) async {
    final stockActual = await leerLitrosTanqueCache() ??
        (await leerResumenAdminCacheado())?.lecheEnTanqueLitros ??
        0.0;
    if (litrosVendidos > stockActual + 1e-6) {
      throw ApiException(
        'Stock insuficiente en tanque: intentas despachar ${litrosVendidos.toStringAsFixed(1)} L pero solo hay ${stockActual.toStringAsFixed(1)} L aptos.',
      );
    }

    final fIso = fechaDespachoIso.substring(0, 10);
    final montoTotal =
        double.parse((litrosVendidos * precioUnitarioLitro).toStringAsFixed(2));
    final venta = VentaLecheRegistro(
      idVentaLeche: 'vle-${_uuid.v4()}',
      fechaDespacho: fIso,
      litrosVendidos: litrosVendidos,
      precioUnitarioLitro: precioUnitarioLitro,
      montoTotal: montoTotal,
      compradorDestino: compradorDestino.trim(),
      pendienteSync: true,
    );

    await guardarLitrosTanqueCache(stockActual - litrosVendidos);
    final previas = await leerVentasLecheCacheadas();
    await guardarVentasLecheCache([venta, ...previas]);

    final finPrevias = await leerFinanzasCacheadas();
    await guardarFinanzasCache([
      TransaccionFinancieraItem(
        idTransaccion: 'trx-${_uuid.v4()}',
        tipoMovimiento: 'Ingreso',
        categoria: 'Venta de Leche',
        monto: montoTotal,
        fechaTransaccion: fIso,
        descripcion:
            'Despacho ${litrosVendidos.toStringAsFixed(1)} L a \$${precioUnitarioLitro.toStringAsFixed(2)}/L -> ${venta.compradorDestino}',
        pendienteSync: true,
      ),
      ...finPrevias,
    ]);

    await encolarOperacionPendiente(
      tipoOperacion: 'VENTA_LECHE',
      endpointDestino: '/api/v1/ventas/leche',
      payload: {
        'fecha_despacho': fIso,
        'litros_vendidos': litrosVendidos,
        'precio_unitario_litro': precioUnitarioLitro,
        'comprador_destino': venta.compradorDestino,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (venta, true);
    }
    return (venta, false);
  }

  Future<(RegistroPesajeItem, String?, bool)> registrarPesajeLocalYRemoto({
    required AnimalCache animal,
    required double nuevoPesoKg,
    required String fechaPesajeIso,
    required bool permitirRed,
  }) async {
    final actual =
        _mapaPadronPorNumero[animal.numeroIdentificador] ?? animal;
    final fIso = fechaPesajeIso.substring(0, 10);

    final (dias, gdp, desempeno, sugerencia) =
        RegistroPesajeItem.calcularMetricasGdp(
      pesoActualKg: nuevoPesoKg,
      pesoPrevioKg: actual.ultimoPesoKg,
      fechaUltimoPesajeIso: actual.fechaUltimoPesaje,
      fechaNuevaIso: fIso,
      condicionActual: actual.condicionFisiologica,
      sexo: actual.sexo,
    );

    final nuevaCondicion = ReglasZootecnicas.promoverCondicionPorPeso(
      sexo: actual.sexo,
      condicionActual: actual.condicionFisiologica,
      pesoKg: nuevoPesoKg,
    );

    final item = RegistroPesajeItem(
      idPesaje: 'pes-${_uuid.v4()}',
      numeroIdentificador: actual.numeroIdentificador,
      nombreAlias: actual.nombreAlias,
      condicionFisiologica: nuevaCondicion,
      fechaPesaje: fIso,
      pesoKg: nuevoPesoKg,
      pesoPrevioKg: actual.ultimoPesoKg,
      diasTranscurridos: dias,
      gdpKgDia: gdp,
      desempeno: desempeno,
      pendienteSync: true,
    );

    final animalActualizado = actual.copyWith(
      condicionFisiologica: nuevaCondicion,
      ultimoPesoKg: nuevoPesoKg,
      fechaUltimoPesaje: fIso,
    );
    await localDb.insertarOActualizarAnimalCache(animalActualizado);
    _mapaPadronPorNumero[actual.numeroIdentificador] = animalActualizado;

    final previos = await leerPesajesCacheados();
    await guardarPesajesCache([item, ...previos]);

    await encolarOperacionPendiente(
      tipoOperacion: 'PESAJE',
      endpointDestino: '/api/v1/campo/pesajes',
      payload: {
        'numero_identificador': actual.numeroIdentificador,
        'fecha_pesaje': fIso,
        'peso_kg': nuevoPesoKg,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (item, sugerencia, true);
    }
    return (item, sugerencia, false);
  }

  // --- Operaciones del Sprint 4: Gestión Reproductiva y Partos con Alta Automática de Cría (Módulo 5) ---

  Future<(EventoReproductivoItem, AnimalCache?, bool)>
      registrarEventoReproductivoLocalYRemoto({
    required AnimalCache hembra,
    required String tipoEvento,
    String? tipoServicio,
    AnimalCache? machoReproductor,
    ToroInseminacion? toroInseminacion,
    String? codigoPajuelaToroExterno,
    required String fechaEventoIso,
    required String resultado,
    String? observaciones,
    DatosCriaDraft? datosCria,
    String? nombreAutor,
    required bool permitirRed,
  }) async {
    final hembraActual =
        _mapaPadronPorNumero[hembra.numeroIdentificador] ?? hembra;
    if (hembraActual.sexo != 'Hembra') {
      throw const ApiException(
        'Solo los ejemplares hembra pueden registrar eventos reproductivos.',
      );
    }
    if (!hembraActual.esHembraReproductiva) {
      throw ApiException(
        '#${hembraActual.numeroIdentificador}${hembraActual.nombreAlias.isNotEmpty ? ' (${hembraActual.nombreAlias})' : ''} está en etapa "${hembraActual.condicionFisiologica}". Solo novillas y vacas adultas pueden registrar eventos reproductivos.',
      );
    }

    final cfg = await leerConfiguracionCacheada();
    final fIso = fechaEventoIso.length >= 10
        ? fechaEventoIso.substring(0, 10)
        : DateTime.now().toIso8601String().substring(0, 10);

    String nuevaCondicionMadre =
        ReglasZootecnicas.normalizarCondicion(hembraActual.condicionFisiologica);
    bool nuevaPrenadaMadre = hembraActual.estaPrenada;
    String? fechaPartoEst;
    String? fechaSecadoEst;
    String? nuevaFechaServicio = hembraActual.fechaUltimoServicio;
    String? nuevoTipoServicio = hembraActual.tipoServicioActual;
    String? nuevoIdPadrote = hembraActual.idPadroteActual;
    String? nuevoNumPadrote = hembraActual.numeroPadroteActual;
    String? nuevoNomPadrote = hembraActual.nombrePadroteActual;
    String? nuevoIdToroIa = hembraActual.idToroInseminacionActual;
    String? nuevoCodToroIa = hembraActual.codigoToroIaActual;
    String? nuevoNomToroIa = hembraActual.nombreToroIaActual;
    String? nuevaFechaUltimoParto = hembraActual.fechaUltimoParto;
    bool limpiarServicio = false;
    AnimalCache? criaCreada;
    String? idCriaGenerada;

    final numMachoClean = machoReproductor?.numeroIdentificador.trim();
    final tipoServicioFinal = (tipoServicio != null && tipoServicio.isNotEmpty)
        ? tipoServicio
        : (toroInseminacion != null
            ? 'Inseminación Artificial'
            : (machoReproductor != null ? 'Monta Natural' : null));

    final obsFinal = [
      if (codigoPajuelaToroExterno != null &&
          codigoPajuelaToroExterno.trim().isNotEmpty &&
          machoReproductor == null &&
          toroInseminacion == null)
        'Toro/Pajuela: ${codigoPajuelaToroExterno.trim()}',
      if (observaciones != null && observaciones.trim().isNotEmpty)
        observaciones.trim(),
    ].join(' | ');

    if (tipoEvento == 'Inseminación / Monta' ||
        tipoEvento == 'Diagnóstico Preñez') {
      final resLow = resultado.toLowerCase();
      if (resLow.contains('vacía') || resLow.contains('negativ')) {
        nuevaPrenadaMadre = false;
        limpiarServicio = true;
      } else {
        nuevaPrenadaMadre = true;
        nuevaFechaServicio = fIso;
        nuevoTipoServicio = tipoServicioFinal ?? nuevoTipoServicio;
        if (machoReproductor != null) {
          nuevoIdPadrote = machoReproductor.idAnimal;
          nuevoNumPadrote = machoReproductor.numeroIdentificador;
          nuevoNomPadrote = machoReproductor.nombreAlias;
          nuevoIdToroIa = null;
          nuevoCodToroIa = null;
          nuevoNomToroIa = null;
        } else if (toroInseminacion != null) {
          nuevoIdToroIa = toroInseminacion.idToroIa;
          nuevoCodToroIa = toroInseminacion.codigoPajuela;
          nuevoNomToroIa = toroInseminacion.nombreToro;
          nuevoIdPadrote = null;
          nuevoNumPadrote = null;
          nuevoNomPadrote = null;
        }
        final (fParto, fSecado, _) =
            EventoReproductivoItem.proyectarFechasGestacion(
          fechaServicioIso: fIso,
          diasGestacionRef: cfg.diasGestacionRef,
          diasAlertaSecado: cfg.diasAlertaSecado,
        );
        fechaPartoEst = fParto;
        fechaSecadoEst = fSecado;
      }
    } else if (tipoEvento == 'Secado') {
      nuevaCondicionMadre = 'Vaca escotera';
      nuevaPrenadaMadre = true;
    } else if (tipoEvento == 'Aborto') {
      nuevaPrenadaMadre = false;
      limpiarServicio = true;
    } else if (tipoEvento == 'Parto') {
      if (datosCria == null) {
        throw const ApiException(
          'Completa los datos de identificación de la cría para registrar el parto.',
        );
      }
      final numCriaClean =
          datosCria.numeroIdentificador.trim().replaceAll('#', '');
      if (numCriaClean.isEmpty) {
        throw const ApiException(
          'Ingresa el N° Identificador único para la nueva cría.',
        );
      }
      final dup = _mapaPadronPorNumero[numCriaClean];
      if (dup != null) {
        final etiquetaDup = dup.nombreAlias.isEmpty
            ? '#${dup.numeroIdentificador}'
            : '"${dup.nombreAlias}"';
        throw ApiException(
          'El N° Identificador #$numCriaClean ya está ocupado en el censo activo por $etiquetaDup.',
        );
      }
      if (datosCria.pesoNacerKg <= 0) {
        throw const ApiException(
          'Ingresa un peso al nacer válido (mayor a 0 kg).',
        );
      }

      idCriaGenerada = datosCria.idAnimal ?? 'ani-${_uuid.v4()}';
      final hierroCria = datosCria.hierro.trim().isEmpty
          ? (cfg.hierroOficial.isEmpty
              ? hembraActual.hierro
              : cfg.hierroOficial)
          : datosCria.hierro.trim();
      final condCria = datosCria.sexo == 'Macho' ? 'Becerro' : 'Becerra';

      criaCreada = AnimalCache(
        idAnimal: idCriaGenerada,
        numeroIdentificador: numCriaClean,
        hierro: hierroCria,
        nombreAlias: datosCria.nombreAlias.trim(),
        sexo: datosCria.sexo,
        fechaNacimiento: fIso,
        idRaza: datosCria.idRaza,
        nombreRaza: datosCria.nombreRaza,
        idLote: datosCria.idLote ?? hembraActual.idLote,
        nombreLote: hembraActual.nombreLote,
        proposito: 'Doble Propósito',
        condicionFisiologica: condCria,
        estaPrenada: false,
        ultimoPesoKg: datosCria.pesoNacerKg,
        fechaUltimoPesaje: fIso,
        numeroMadre: hembraActual.numeroIdentificador,
        numeroPadre: (numMachoClean != null && numMachoClean.isNotEmpty)
            ? numMachoClean
            : hembraActual.numeroPadroteActual,
        enRetiroLeche: false,
        enRetiroCarne: false,
      );

      // 1. Incorpora inmediatamente al becerro/a en el padrón activo local O(1)
      await localDb.insertarOActualizarAnimalCache(criaCreada);
      _mapaPadronPorNumero[numCriaClean] = criaCreada;

      // 2. La madre pasa a Vaca parida, registra fecha_ultimo_parto y queda lista para ordeño
      nuevaCondicionMadre = 'Vaca parida';
      nuevaPrenadaMadre = false;
      nuevaFechaUltimoParto = fIso;
      limpiarServicio = true;
    }

    final madreActualizada = hembraActual.copyWith(
      condicionFisiologica: nuevaCondicionMadre,
      estaPrenada: nuevaPrenadaMadre,
      limpiarServicio: limpiarServicio,
      fechaUltimoServicio: limpiarServicio ? null : nuevaFechaServicio,
      tipoServicioActual: limpiarServicio ? null : nuevoTipoServicio,
      idPadroteActual: limpiarServicio ? null : nuevoIdPadrote,
      numeroPadroteActual: limpiarServicio ? null : nuevoNumPadrote,
      nombrePadroteActual: limpiarServicio ? null : nuevoNomPadrote,
      idToroInseminacionActual: limpiarServicio ? null : nuevoIdToroIa,
      codigoToroIaActual: limpiarServicio ? null : nuevoCodToroIa,
      nombreToroIaActual: limpiarServicio ? null : nuevoNomToroIa,
      fechaUltimoParto: nuevaFechaUltimoParto,
    );
    await localDb.insertarOActualizarAnimalCache(madreActualizada);
    _mapaPadronPorNumero[hembraActual.numeroIdentificador] = madreActualizada;

    final evento = EventoReproductivoItem(
      idEventoReproductivo: 'rep-${_uuid.v4()}',
      numeroHembra: hembraActual.numeroIdentificador,
      nombreHembra: hembraActual.nombreAlias,
      tipoEvento: tipoEvento,
      tipoServicio: tipoServicioFinal,
      numeroMacho: numMachoClean,
      nombreMacho: machoReproductor?.nombreAlias,
      idToroInseminacion: toroInseminacion?.idToroIa,
      codigoToroIa: toroInseminacion?.codigoPajuela,
      nombreToroIa: toroInseminacion?.nombreToro,
      fechaEvento: fIso,
      resultado: resultado.trim(),
      fechaEstimadaParto: fechaPartoEst,
      fechaAlertaSecado: fechaSecadoEst,
      numeroCria: criaCreada?.numeroIdentificador,
      observaciones: obsFinal.isEmpty ? null : obsFinal,
      nombreUsuario: nombreAutor,
      pendienteSync: true,
    );

    final previos = await leerReproduccionCacheada();
    await guardarReproduccionCache([evento, ...previos]);

    await encolarOperacionPendiente(
      tipoOperacion: 'REPRODUCCION',
      endpointDestino: '/api/v1/campo/reproduccion',
      payload: {
        'id_hembra': hembraActual.idAnimal,
        'numero_hembra': hembraActual.numeroIdentificador,
        'tipo_evento': tipoEvento,
        'tipo_servicio': ?tipoServicioFinal,
        if (machoReproductor != null) 'id_macho': machoReproductor.idAnimal,
        if (numMachoClean != null && numMachoClean.isNotEmpty)
          'numero_macho': numMachoClean,
        if (toroInseminacion != null)
          'id_toro_inseminacion': toroInseminacion.idToroIa,
        'fecha_evento': fIso,
        'resultado': evento.resultado,
        if (obsFinal.isNotEmpty) 'observaciones': obsFinal,
        if (datosCria != null && idCriaGenerada != null)
          'datos_cria': datosCria.toApiPayload(idGenerado: idCriaGenerada),
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (evento, criaCreada, true);
    }
    return (evento, criaCreada, false);
  }

  // --- Operaciones del Sprint 5: Caja y Costos Directos (Módulo 6) ---

  Future<(TransaccionFinancieraItem, bool)>
      registrarTransaccionFinancieraLocalYRemota({
    required String tipoMovimiento,
    required String categoria,
    required double monto,
    required String fechaTransaccionIso,
    required String descripcion,
    String? nombreAutor,
    required bool permitirRed,
  }) async {
    if (monto <= 0) {
      throw const ApiException('El monto debe ser mayor a 0.');
    }
    if (descripcion.trim().isEmpty) {
      throw const ApiException(
        'Ingresa un concepto o descripción del movimiento.',
      );
    }

    final fIso = fechaTransaccionIso.length >= 10
        ? fechaTransaccionIso.substring(0, 10)
        : DateTime.now().toIso8601String().substring(0, 10);

    final item = TransaccionFinancieraItem(
      idTransaccion: 'trx-${_uuid.v4()}',
      tipoMovimiento: tipoMovimiento,
      categoria: categoria.trim(),
      monto: double.parse(monto.toStringAsFixed(2)),
      fechaTransaccion: fIso,
      descripcion: descripcion.trim(),
      nombreUsuario: nombreAutor,
      pendienteSync: true,
    );

    final previas = await leerFinanzasCacheadas();
    await guardarFinanzasCache([item, ...previas]);

    await encolarOperacionPendiente(
      tipoOperacion: 'TRANSACCION_FINANCIERA',
      endpointDestino: '/api/v1/finanzas',
      payload: {
        'tipo_movimiento': item.tipoMovimiento,
        'categoria': item.categoria,
        'monto': item.monto,
        'fecha_transaccion': item.fechaTransaccion,
        'descripcion': item.descripcion,
      },
    );

    if (permitirRed && await api.verificarSaludServidor()) {
      await sincronizarColaFifo();
      return (item, true);
    }
    return (item, false);
  }
}
