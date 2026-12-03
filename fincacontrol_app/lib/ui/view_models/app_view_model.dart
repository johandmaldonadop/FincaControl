import 'dart:async';
import 'package:flutter/foundation.dart';

import '../../data/repositories/finca_repository.dart';
import '../../data/services/api_service.dart';
import '../../domain/models/app_models.dart';

enum ModuloActivo {
  inicioAdmin,
  terminalOperador,
  usuariosRoles,
  configuracionFinca,
}

class AppViewModel extends ChangeNotifier {
  final FincaRepository repo;
  final bool habilitarMonitorAutomatico;
  Timer? _syncTimer;
  bool _sincronizandoFondo = false;

  AppViewModel({
    required this.repo,
    this.habilitarMonitorAutomatico = true,
  });

  bool inicializando = true;
  bool cargando = false;
  String? mensajeError;

  // Control del flujo inicial estilo Play Store
  bool onboardingCompletado = false;
  String modoPreferido = 'LOCAL'; // 'NUBE' | 'LOCAL'

  UsuarioSistema? usuarioActual;
  ModuloActivo moduloActual = ModuloActivo.inicioAdmin;

  // Estado real de red vs. pausa manual de prueba en campo
  bool enLinea = false;
  bool pausaManualSinSenal = false;

  // Datos vivos (funcionan tanto en línea como 100% en local)
  ConfiguracionFinca configuracion = ConfiguracionFinca.vaciaInicial();
  List<RazaBovina> razas = RazaBovina.catalogoBaseInicial();
  ResumenEjecutivoAdmin? resumenAdmin;
  List<UsuarioSistema> directorioUsuarios = [];

  // Estado del buscador de corral (Operador)
  String busquedaCorral = '';
  String filtroChipCorral = 'TODAS';

  bool get requiereConfiguracionInicial => !onboardingCompletado;
  bool get sesionAutenticada => usuarioActual != null;
  bool get esAdmin => usuarioActual?.rol == RolUsuario.administrador;
  String get urlServidor => repo.api.baseUrl;
  int get colaPendienteCount => repo.cantidadColaPendiente;
  List<OperacionColaCampo> get colaPendiente => repo.colaPendienteMemoria;

  List<AnimalCache> get resultadosCorral =>
      repo.buscarEnCorral(busquedaCorral, filtroChip: filtroChipCorral);

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  void _iniciarMonitorSincronizacionAutomatica() {
    _syncTimer?.cancel();
    if (!habilitarMonitorAutomatico) return;
    _syncTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      verificarYSincronizarEnSegundoPlano();
    });
  }

  Future<void> inicializar() async {
    inicializando = true;
    notifyListeners();
    try {
      final estado = await repo.restaurarEstadoArranque();
      onboardingCompletado = estado.onboardingCompletado;
      modoPreferido = estado.modoPreferido;
      configuracion = await repo.leerConfiguracionCacheada();
      razas = await repo.leerRazasCacheadas();

      if (estado.usuarioSesionActiva != null) {
        usuarioActual = estado.usuarioSesionActiva;
        moduloActual = usuarioActual!.rol == RolUsuario.administrador
            ? ModuloActivo.inicioAdmin
            : ModuloActivo.terminalOperador;
        await cargarDatosLocalesInmediatos();
        // Intenta conectar y sincronizar en segundo plano sin bloquear el arranque offline
        unawaited(verificarYSincronizarEnSegundoPlano());
      }
      _iniciarMonitorSincronizacionAutomatica();
    } catch (_) {
      // Garantiza arranque limpio offline
    } finally {
      inicializando = false;
      notifyListeners();
    }
  }

  Future<void> cargarDatosLocalesInmediatos() async {
    configuracion = await repo.leerConfiguracionCacheada();
    razas = await repo.leerRazasCacheadas();
    final cuentas = await repo.leerCuentasLocales();
    directorioUsuarios = cuentas.map((c) => c.usuario).toList();
    if (esAdmin) {
      resumenAdmin = await repo.construirResumenLocalActual();
    }
    notifyListeners();
  }

  /// Aunque el usuario haya elegido Modo Local, si hay conexión a internet
  /// sube automáticamente todo lo pendiente a la base de datos central (SQLite Cloud).
  Future<int> verificarYSincronizarEnSegundoPlano() async {
    if (pausaManualSinSenal || _sincronizandoFondo || !onboardingCompletado) {
      return 0;
    }
    _sincronizandoFondo = true;
    try {
      final disponible = await repo.api.verificarSaludServidor();
      enLinea = disponible;
      if (!disponible) {
        notifyListeners();
        return 0;
      }

      int subidos = 0;
      if (repo.cantidadColaPendiente > 0) {
        subidos = await repo.sincronizarColaFifo();
      }
      if (sesionAutenticada) {
        await refrescarDatosDesdeServidorSilencioso();
      }
      notifyListeners();
      return subidos;
    } catch (_) {
      enLinea = false;
      notifyListeners();
      return 0;
    } finally {
      _sincronizandoFondo = false;
    }
  }

  Future<void> refrescarDatosDesdeServidorSilencioso() async {
    if (!sesionAutenticada || !enLinea || pausaManualSinSenal) return;
    try {
      final (cfg, listaRazas) = await repo.sincronizarCacheDesdeServidor();
      configuracion = cfg;
      razas = listaRazas;

      if (esAdmin) {
        final resumenRemoto = await repo.api.obtenerResumenRapidoAdmin();
        resumenAdmin = resumenRemoto;
        await repo.guardarResumenAdminCache(resumenRemoto);

        final remotos = await repo.api.listarUsuarios();
        directorioUsuarios = remotos;
      }
      notifyListeners();
    } catch (_) {
      await cargarDatosLocalesInmediatos();
    }
  }

  Future<void> actualizarUrlServidor(String nuevaUrl) async {
    await repo.guardarUrlServidor(nuevaUrl);
    notifyListeners();
  }

  // --- Acciones del Asistente de Configuración Inicial (Primera Vez) ---

  Future<bool> finalizarOnboardingConectadoNube({
    required String nombreCompleto,
    required String cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String credencial,
    required ConfiguracionFinca datosFinca,
  }) async {
    cargando = true;
    mensajeError = null;
    notifyListeners();
    try {
      final user = await repo.completarOnboardingEnNube(
        nombreCompleto: nombreCompleto,
        cedulaTelefono: cedulaTelefono,
        cargoFinca: cargoFinca,
        identificadorAcceso: identificadorAcceso,
        credencial: credencial,
        configuracion: datosFinca,
      );
      onboardingCompletado = true;
      modoPreferido = 'NUBE';
      usuarioActual = user;
      enLinea = true;
      pausaManualSinSenal = false;
      moduloActual = ModuloActivo.inicioAdmin;
      await cargarDatosLocalesInmediatos();
      await refrescarDatosDesdeServidorSilencioso();
      _iniciarMonitorSincronizacionAutomatica();
      return true;
    } on ApiException catch (e) {
      mensajeError = e.message;
      return false;
    } catch (_) {
      mensajeError =
          'No se pudo conectar al servidor (${repo.api.baseUrl}). Revisa tu conexión o elige "Guardar en Local y Continuar Sin Internet".';
      return false;
    } finally {
      cargando = false;
      notifyListeners();
    }
  }

  Future<void> finalizarOnboardingEnModoLocal({
    required String nombreCompleto,
    required String cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String credencial,
    required ConfiguracionFinca datosFinca,
  }) async {
    cargando = true;
    mensajeError = null;
    notifyListeners();
    try {
      final user = await repo.completarOnboardingEnLocal(
        nombreCompleto: nombreCompleto,
        cedulaTelefono: cedulaTelefono,
        cargoFinca: cargoFinca,
        identificadorAcceso: identificadorAcceso,
        credencial: credencial,
        configuracion: datosFinca,
      );
      onboardingCompletado = true;
      modoPreferido = 'LOCAL';
      usuarioActual = user;
      enLinea = false;
      pausaManualSinSenal = false;
      moduloActual = ModuloActivo.inicioAdmin;
      await cargarDatosLocalesInmediatos();
      _iniciarMonitorSincronizacionAutomatica();
      // Si en ese instante sí hay internet disponible, sincroniza en segundo plano automáticamente
      unawaited(verificarYSincronizarEnSegundoPlano());
    } finally {
      cargando = false;
      notifyListeners();
    }
  }

  Future<bool> vincularFincaExistente({
    required String identificador,
    required String credencial,
  }) async {
    cargando = true;
    mensajeError = null;
    notifyListeners();
    try {
      final user = await repo.vincularDispositivoFincaExistente(
        login: identificador,
        credencial: credencial,
      );
      onboardingCompletado = true;
      modoPreferido = 'NUBE';
      usuarioActual = user;
      enLinea = true;
      pausaManualSinSenal = false;
      moduloActual = user.rol == RolUsuario.administrador
          ? ModuloActivo.inicioAdmin
          : ModuloActivo.terminalOperador;
      await cargarDatosLocalesInmediatos();
      await refrescarDatosDesdeServidorSilencioso();
      _iniciarMonitorSincronizacionAutomatica();
      return true;
    } on ApiException catch (e) {
      mensajeError = e.message;
      return false;
    } catch (_) {
      mensajeError =
          'No se pudo conectar al servidor (${repo.api.baseUrl}) para vincular este teléfono.';
      return false;
    } finally {
      cargando = false;
      notifyListeners();
    }
  }

  // --- Inicio y Cierre de Sesión Estándar (Online + Offline) ---

  Future<bool> login(String identificador, String credencial) async {
    if (identificador.trim().isEmpty || credencial.trim().isEmpty) {
      mensajeError = 'Ingresa tu usuario y contraseña para continuar.';
      notifyListeners();
      return false;
    }

    cargando = true;
    mensajeError = null;
    notifyListeners();
    try {
      final (user, autenticadoOnline) = await repo.iniciarSesion(
        identificador,
        credencial,
        permitirRed: !pausaManualSinSenal,
      );
      usuarioActual = user;
      enLinea = autenticadoOnline;
      moduloActual = user.rol == RolUsuario.administrador
          ? ModuloActivo.inicioAdmin
          : ModuloActivo.terminalOperador;
      await cargarDatosLocalesInmediatos();
      if (autenticadoOnline) {
        await refrescarDatosDesdeServidorSilencioso();
      }
      return true;
    } on ApiException catch (e) {
      mensajeError = e.message;
      return false;
    } catch (_) {
      mensajeError = 'Usuario o contraseña inválidos.';
      return false;
    } finally {
      cargando = false;
      notifyListeners();
    }
  }

  Future<void> cerrarSesion() async {
    await repo.cerrarSesion();
    usuarioActual = null;
    mensajeError = null;
    notifyListeners();
  }

  void limpiarError() {
    if (mensajeError != null) {
      mensajeError = null;
      notifyListeners();
    }
  }

  void navegarA(ModuloActivo destino) {
    if (!esAdmin && destino != ModuloActivo.terminalOperador) {
      moduloActual = ModuloActivo.terminalOperador;
    } else {
      moduloActual = destino;
    }
    notifyListeners();
    cargarDatosLocalesInmediatos();
    if (enLinea && !pausaManualSinSenal) {
      refrescarDatosDesdeServidorSilencioso();
    }
  }

  Future<void> refrescarVistaActual() async {
    await cargarDatosLocalesInmediatos();
    if (!pausaManualSinSenal) {
      await verificarYSincronizarEnSegundoPlano();
    }
  }

  Future<String> alternarConectividad() async {
    if (!pausaManualSinSenal && enLinea) {
      // El usuario fuerza modo Sin Señal para trabajar o probar offline
      pausaManualSinSenal = true;
      enLinea = false;
      await cargarDatosLocalesInmediatos();
      return '🟠 Modo Local / Sin Señal activado: todo cambio se guarda en el teléfono y se subirá al reconectar.';
    } else {
      pausaManualSinSenal = false;
      final ok = await repo.api.verificarSaludServidor();
      enLinea = ok;
      if (ok) {
        final subidos = await sincronizarColaAhora();
        return subidos > 0
            ? '🟢 En Línea: $subidos cambio(s) locales sincronizados con la Base de Datos.'
            : '🟢 Conectado en Línea con la Base de Datos Central.';
      } else {
        await cargarDatosLocalesInmediatos();
        return '📱 Sin conexión al servidor por ahora: trabajando en Modo Local (se sincronizará automáticamente cuando vuelva el internet).';
      }
    }
  }

  void actualizarBusquedaCorral(String q) {
    busquedaCorral = q;
    notifyListeners();
  }

  void seleccionarChipCorral(String chip) {
    filtroChipCorral = chip;
    if (chip == 'TODAS') {
      busquedaCorral = '';
    }
    notifyListeners();
  }

  Future<String> registrarCapturaRapidaPruebaCola({
    required String numeroAnimal,
    required double litros,
    required String jornada,
  }) async {
    final hoy = DateTime.now().toIso8601String();
    final payload = {
      'numero_identificador': numeroAnimal,
      'fecha_hora': hoy,
      'jornada': jornada,
      'cantidad_litros': litros,
    };
    await repo.encolarOperacionPendiente(
      tipoOperacion: 'ORDENO',
      endpointDestino: '/api/v1/campo/ordenos',
      payload: payload,
    );
    await cargarDatosLocalesInmediatos();

    if (!pausaManualSinSenal && await repo.api.verificarSaludServidor()) {
      enLinea = true;
      final subidos = await sincronizarColaAhora();
      return '✅ Ordeño de #$numeroAnimal ($litros L) guardado y sincronizado en la Base de Datos ($subidos enviado).';
    }
    enLinea = false;
    notifyListeners();
    return '📥 Guardado en el teléfono (Cola Local FIFO). Se enviará automáticamente cuando haya internet.';
  }

  Future<int> sincronizarColaAhora() async {
    cargando = true;
    notifyListeners();
    try {
      pausaManualSinSenal = false;
      final ok = await repo.api.verificarSaludServidor();
      enLinea = ok;
      if (!ok) return 0;
      final n = await repo.sincronizarColaFifo();
      await cargarDatosLocalesInmediatos();
      await refrescarDatosDesdeServidorSilencioso();
      return n;
    } finally {
      cargando = false;
      notifyListeners();
    }
  }

  // --- Operaciones Administrativas (Ahora funcionan TANTO en Local como En Línea) ---

  Future<void> cargarDirectorioUsuarios() async {
    await cargarDatosLocalesInmediatos();
    if (!pausaManualSinSenal && esAdmin) {
      final ok = await repo.api.verificarSaludServidor();
      enLinea = ok;
      if (ok) {
        await refrescarDatosDesdeServidorSilencioso();
      }
    }
  }

  Future<bool> crearNuevoUsuario({
    required String nombreCompleto,
    required String cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String pin,
    required RolUsuario rol,
  }) async {
    final sincronizadoYa = await repo.crearUsuarioLocalYRemoto(
      nombreCompleto: nombreCompleto,
      cedulaTelefono: cedulaTelefono,
      cargoFinca: cargoFinca,
      identificadorAcceso: identificadorAcceso,
      credencial: pin,
      rol: rol,
      permitirRed: !pausaManualSinSenal,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return sincronizadoYa;
  }

  Future<bool> cambiarEstadoAccesoUsuario(String idUsuario, bool activo) async {
    final sincronizadoYa = await repo.cambiarEstadoUsuarioLocalYRemoto(
      idUsuario: idUsuario,
      activo: activo,
      permitirRed: !pausaManualSinSenal,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return sincronizadoYa;
  }

  Future<bool> restablecerPinUsuario(String idUsuario, String nuevoPin) async {
    final sincronizadoYa = await repo.cambiarPinUsuarioLocalYRemoto(
      idUsuario: idUsuario,
      nuevoPin: nuevoPin,
      permitirRed: !pausaManualSinSenal,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    return sincronizadoYa;
  }

  Future<bool> guardarParametrosFinca(ConfiguracionFinca nuevaCfg) async {
    final sincronizadoYa = await repo.guardarParametrosFincaLocalYRemoto(
      nuevaCfg,
      permitirRed: !pausaManualSinSenal,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return sincronizadoYa;
  }

  Future<bool> agregarNuevaRaza(String nombreRaza) async {
    final sincronizadoYa = await repo.agregarRazaLocalYRemota(
      nombreRaza,
      permitirRed: !pausaManualSinSenal,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return sincronizadoYa;
  }
}
