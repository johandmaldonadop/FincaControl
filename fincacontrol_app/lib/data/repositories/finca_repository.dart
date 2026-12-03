import 'dart:collection';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/app_models.dart';
import '../services/api_service.dart';
import '../services/local_sqlite_service.dart';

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
  static const String _kJwtToken = 'fc_jwt_token';
  static const String _kUserJson = 'fc_user_json';
  static const String _kSyncLogin = 'fc_session_sync_login';
  static const String _kSyncCred = 'fc_session_sync_cred';

  final ApiService api;
  final LocalSqliteService localDb;
  final Uuid _uuid = const Uuid();

  // Estructuras en memoria O(1) y FIFO:
  final Map<String, AnimalCache> _mapaPadronPorNumero = {};
  final Set<String> _retirosActivosSet = {};
  final Queue<OperacionColaCampo> _colaFifo = Queue<OperacionColaCampo>();

  FincaRepository({required this.api, required this.localDb});

  List<AnimalCache> get listaPadronMemoria =>
      _mapaPadronPorNumero.values.toList()
        ..sort(
          (a, b) => a.numeroIdentificador.compareTo(b.numeroIdentificador),
        );

  List<OperacionColaCampo> get colaPendienteMemoria => _colaFifo.toList();
  int get cantidadColaPendiente => _colaFifo.length;

  /// Hash determinista SHA-256 con salt de dominio para validar contraseñas/PIN sin internet.
  String calcularHashOffline(String login, String credencial) {
    final normLogin = login.trim().toLowerCase().replaceAll(' ', '');
    final normCred = credencial.trim();
    final bytes = utf8.encode('fincacontrol_auth_v2::$normLogin::$normCred');
    return sha256.convert(bytes).toString();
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
  }) {
    Iterable<AnimalCache> base = _mapaPadronPorNumero.values;

    if (filtroChip == 'PARIDAS') {
      base = base.where(
        (a) => a.condicionFisiologica.toLowerCase().contains('parida'),
      );
    } else if (filtroChip == 'RETIRO') {
      base =
          base.where((a) => _retirosActivosSet.contains(a.numeroIdentificador));
    } else if (filtroChip == 'PRENADAS') {
      base = base.where((a) => a.estaPrenada);
    }

    final clean = query.trim().replaceAll('#', '');
    if (clean.isEmpty) {
      final list = base.toList()
        ..sort(
          (a, b) => a.numeroIdentificador.compareTo(b.numeroIdentificador),
        );
      return list;
    }

    if (filtroChip == 'TODAS' && _mapaPadronPorNumero.containsKey(clean)) {
      return [_mapaPadronPorNumero[clean]!];
    }

    final qLower = clean.toLowerCase();
    final res = base.where((a) {
      return a.numeroIdentificador.toLowerCase().contains(qLower) ||
          a.nombreAlias.toLowerCase().contains(qLower) ||
          a.nombreRaza.toLowerCase().contains(qLower) ||
          a.condicionFisiologica.toLowerCase().contains(qLower);
    }).toList()
      ..sort((a, b) => a.numeroIdentificador.compareTo(b.numeroIdentificador));
    return res;
  }

  bool animalEnRetiroO1(String numeroIdentificador) {
    return _retirosActivosSet
        .contains(numeroIdentificador.trim().replaceAll('#', ''));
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

  Future<ResumenEjecutivoAdmin?> leerResumenAdminCacheado() async {
    final raw = await localDb.leerReferenciaJson('RESUMEN_ADMIN_CACHE');
    if (raw == null || raw.isEmpty) return null;
    return ResumenEjecutivoAdmin.fromApiJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
  }

  Future<ResumenEjecutivoAdmin> construirResumenLocalActual() async {
    final cfg = await leerConfiguracionCacheada();
    final previo = await leerResumenAdminCacheado();
    final hoyPrefijo = DateTime.now().toIso8601String().substring(0, 10);

    double litrosColaHoy = 0.0;
    for (final op in _colaFifo) {
      if (op.tipoOperacion == 'ORDENO') {
        final fh = op.payload['fecha_hora']?.toString() ?? '';
        final numAnimal =
            op.payload['numero_identificador']?.toString() ?? '';
        final litros = (op.payload['cantidad_litros'] as num?)?.toDouble() ?? 0.0;
        if (fh.startsWith(hoyPrefijo) && !animalEnRetiroO1(numAnimal)) {
          litrosColaHoy += litros;
        }
      }
    }

    return ResumenEjecutivoAdmin.desdeEstadoLocal(
      cfg: cfg,
      padron: listaPadronMemoria,
      litrosOrdenadosColaHoy: litrosColaHoy,
      previoCacheado: previo,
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

    final token = prefs.getString(_kJwtToken);
    if (token != null && token.isNotEmpty) {
      api.setToken(token);
    }

    UsuarioSistema? activeUser;
    final userRaw = prefs.getString(_kUserJson);
    if (onboardingDone && userRaw != null && userRaw.isNotEmpty) {
      activeUser =
          UsuarioSistema.fromJson(jsonDecode(userRaw) as Map<String, dynamic>);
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
    required String loginSync,
    required String credSync,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnboardingDone, true);
    await prefs.setString(_kModoPreferido, modoPreferido);
    await prefs.setString(_kUserJson, jsonEncode(usuarioActivo.toJson()));
    await prefs.setString(_kSyncLogin, loginSync.trim().toLowerCase());
    await prefs.setString(_kSyncCred, credSync.trim());
    if (jwtToken != null && jwtToken.isNotEmpty) {
      api.setToken(jwtToken);
      await prefs.setString(_kJwtToken, jwtToken);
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

  /// Opción A del Paso 3: Conectar ahora a Internet (SQLite Cloud) y respaldar de inmediato.
  Future<UsuarioSistema> completarOnboardingEnNube({
    required String nombreCompleto,
    required String cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String credencial,
    required ConfiguracionFinca configuracion,
  }) async {
    final idLocal = 'usr-${_uuid.v4()}';
    final (token, user, cfgRemota) = await api.bootstrapInicial(
      idUsuario: idLocal,
      nombreCompleto: nombreCompleto,
      cedulaTelefono: cedulaTelefono,
      cargoFinca: cargoFinca,
      identificadorAcceso: identificadorAcceso,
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
      loginSync: user.identificadorAcceso,
      credSync: credencial,
    );
    await sincronizarCacheDesdeServidor();
    return user;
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
      loginSync: loginClean,
      credSync: credencial,
    );
    return user;
  }

  /// Para un segundo teléfono que descarga la app y quiere conectarse a una finca ya registrada en la nube.
  Future<UsuarioSistema> vincularDispositivoFincaExistente({
    required String login,
    required String credencial,
  }) async {
    final (token, user) = await api.login(
      identificadorAcceso: login,
      credencial: credencial,
    );
    await _upsertCuentaLocal(user, credencialPlana: credencial);
    await _marcarOnboardingCompletado(
      modoPreferido: 'NUBE',
      usuarioActivo: user,
      jwtToken: token,
      loginSync: user.identificadorAcceso,
      credSync: credencial,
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
          final (token, user) = await api.login(
            identificadorAcceso: loginClean,
            credencial: credClean,
          );
          await _upsertCuentaLocal(user, credencialPlana: credClean);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_kJwtToken, token);
          await prefs.setString(_kUserJson, jsonEncode(user.toJson()));
          await prefs.setString(_kSyncLogin, loginClean);
          await prefs.setString(_kSyncCred, credClean);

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

    // Validación Offline contra SQLite local (SHA-256)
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

    final hashEsperado = cuenta.credencialHashOffline;
    if (hashEsperado == null ||
        hashEsperado != calcularHashOffline(loginClean, credClean)) {
      throw const ApiException('Usuario o contraseña incorrectos.');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserJson, jsonEncode(cuenta.usuario.toJson()));
    await prefs.setString(_kSyncLogin, loginClean);
    await prefs.setString(_kSyncCred, credClean);

    return (cuenta.usuario, false);
  }

  Future<void> cerrarSesion() async {
    api.setToken(null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kJwtToken);
    await prefs.remove(_kUserJson);
    await prefs.remove(_kSyncLogin);
    await prefs.remove(_kSyncCred);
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
    final cuentas = await leerCuentasLocales();
    if (cuentas.any(
      (c) => c.usuario.identificadorAcceso.toLowerCase() == loginClean,
    )) {
      throw ApiException(
        'El usuario "@$loginClean" ya existe en esta finca.',
      );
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
      final (token, _, _) = await api.bootstrapInicial(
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
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kJwtToken, token);
      await localDb.eliminarDeCola(op.claveEnvioOrigen);
    }

    final restantes = await localDb.leerColaPendienteFifo();
    _colaFifo
      ..clear()
      ..addAll(restantes);
  }

  Future<void> _asegurarTokenValidoParaSincronizar() async {
    if (api.jwtToken != null && api.jwtToken!.isNotEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final savedToken = prefs.getString(_kJwtToken);
    if (savedToken != null && savedToken.isNotEmpty) {
      api.setToken(savedToken);
      return;
    }
    final syncLogin = prefs.getString(_kSyncLogin);
    final syncCred = prefs.getString(_kSyncCred);
    if (syncLogin != null &&
        syncLogin.isNotEmpty &&
        syncCred != null &&
        syncCred.isNotEmpty) {
      final (token, _) = await api.login(
        identificadorAcceso: syncLogin,
        credencial: syncCred,
      );
      await prefs.setString(_kJwtToken, token);
    }
  }

  Future<(ConfiguracionFinca, List<RazaBovina>)>
      sincronizarCacheDesdeServidor() async {
    await _asegurarTokenValidoParaSincronizar();
    final (cfg, razas, padron) = await api.descargarPadronCampo();
    await localDb.guardarPadronActivo(padron);
    await localDb.guardarReferenciaJson('PARAMETROS_CAMPO', cfg.toJson());
    await localDb.guardarReferenciaJson(
      'CATALOGO_RAZAS',
      razas.map((r) => r.toJson()).toList(),
    );
    _reconstruirIndicesEnMemoria(padron);
    return (cfg, razas);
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

    // Re-autenticar con el usuario actualmente en sesión antes de enviar capturas de campo
    final prefs = await SharedPreferences.getInstance();
    final syncLogin = prefs.getString(_kSyncLogin);
    final syncCred = prefs.getString(_kSyncCred);
    if (syncLogin != null &&
        syncCred != null &&
        syncLogin.isNotEmpty &&
        syncCred.isNotEmpty) {
      try {
        final (tok, _) = await api.login(
          identificadorAcceso: syncLogin,
          credencial: syncCred,
        );
        await prefs.setString(_kJwtToken, tok);
      } catch (_) {}
    }

    if (operacionesCampo.isNotEmpty) {
      final resultados = await api.sincronizarColaLote(operacionesCampo);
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
}
