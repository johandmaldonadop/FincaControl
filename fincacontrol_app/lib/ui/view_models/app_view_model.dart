import 'dart:async';
import 'package:flutter/foundation.dart';

import '../../data/repositories/finca_repository.dart';
import '../../data/services/api_service.dart';
import '../../domain/models/app_models.dart';

enum ModuloActivo {
  inicioAdmin,
  terminalOperador,
  ganadoCenso,
  sanidadRetiros,
  ordenoTanque,
  pesajeCarne,
  reproduccionPartos,
  finanzasCaja,
  auditoriaHistorial,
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

  // Control del flujo inicial: 'NUBE' (cuenta verificada + multi-finca) vs 'SOLO_LOCAL' (sin cuenta)
  bool onboardingCompletado = false;
  String modoPreferido = 'SOLO_LOCAL'; // 'NUBE' | 'SOLO_LOCAL' | 'LOCAL'

  UsuarioSistema? usuarioActual;
  ModuloActivo moduloActual = ModuloActivo.inicioAdmin;

  // Estado real de red vs. pausa manual de prueba en campo
  bool enLinea = false;
  bool pausaManualSinSenal = false;

  // Datos vivos (funcionan tanto en línea como 100% en local)
  ConfiguracionFinca configuracion = ConfiguracionFinca.vaciaInicial();
  List<RazaBovina> razas = RazaBovina.catalogoBaseInicial();
  List<LoteFinca> lotes = [];
  List<ToroInseminacion> torosInseminacion = [];
  ResumenEjecutivoAdmin? resumenAdmin;
  List<UsuarioSistema> directorioUsuarios = [];
  List<VentaCanalRegistro> historialVentasCanal = [];
  List<RegistroMuerteAnimal> historialMuertes = [];
  double litrosDisponiblesTanque = 0.0;
  List<EventoSanitarioItem> historialSanidad = [];
  List<RegistroOrdenoItem> historialOrdenos = [];
  List<VentaLecheRegistro> historialVentasLeche = [];
  List<RegistroPesajeItem> historialPesajes = [];
  List<EventoReproductivoItem> historialReproduccion = [];
  ResumenFinancieroKpis resumenFinanciero = const ResumenFinancieroKpis(
    totalIngresos: 0.0,
    totalEgresos: 0.0,
    utilidadNeta: 0.0,
    margenOperativoPct: 0.0,
    totalLitrosProducidos: 0.0,
    costoDirectoPorLitro: 0.0,
  );
  List<TransaccionFinancieraItem> libroFinanciero = [];
  List<RegistroAuditoriaItem> historialAuditoria = [];

  // Estado del buscador de corral (Operador) y del Censo Bovino (Módulo 2)
  String busquedaCorral = '';
  String filtroChipCorral = 'TODAS';
  String busquedaCenso = '';
  String filtroChipCenso = 'TODAS';
  String? filtroLoteCenso;
  bool ordenNumeroDescendente = false;

  bool get requiereConfiguracionInicial => !onboardingCompletado;
  bool get sesionAutenticada => usuarioActual != null;
  bool get esAdmin => usuarioActual?.rol == RolUsuario.administrador;
  bool get esModoSoloLocal => modoPreferido == 'SOLO_LOCAL';
  bool get _permitirRedOperativa => !pausaManualSinSenal && !esModoSoloLocal;
  String get urlServidor => repo.api.baseUrl;
  int get colaPendienteCount => repo.cantidadColaPendiente;
  List<OperacionColaCampo> get colaPendiente => repo.colaPendienteMemoria;

  List<AnimalCache> get resultadosCorral =>
      repo.buscarEnCorral(busquedaCorral, filtroChip: filtroChipCorral);

  List<AnimalCache> get resultadosCenso => repo.buscarEnCorral(
        busquedaCenso,
        filtroChip: filtroChipCenso,
        filtroLoteId: filtroLoteCenso,
        ordenDescendente: ordenNumeroDescendente,
      );

  Map<String, int> get conteoPorCategoria {
    final map = <String, int>{
      for (final c in ReglasZootecnicas.todasLasCondiciones) c: 0,
    };
    for (final a in repo.listaPadronMemoria) {
      final norm =
          ReglasZootecnicas.normalizarCondicion(a.condicionFisiologica);
      map[norm] = (map[norm] ?? 0) + 1;
    }
    return map;
  }

  int get totalDisponiblesParaOrdeno =>
      repo.listaPadronMemoria.where((a) => a.disponibleParaOrdeno).length;

  List<AnimalCache> get vacasPorParir240 =>
      repo.listaPadronMemoria.where((a) => a.porParir240).toList()
        ..sort((a, b) => (b.diasPrenez ?? 0).compareTo(a.diasPrenez ?? 0));

  List<AnimalCache> get vacasVacias =>
      repo.listaPadronMemoria.where((a) => a.esVacaVacia).toList()
        ..sort(
          (a, b) => (b.diasVaciaPostParto ?? -1)
              .compareTo(a.diasVaciaPostParto ?? -1),
        );

  List<AnimalCache> get novillasVacias =>
      repo.listaPadronMemoria.where((a) => a.esNovillaVacia).toList();

  List<AnimalCache> get ganadoEscotero =>
      repo.listaPadronMemoria.where((a) => a.esVacaEscotera).toList();

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  void _iniciarMonitorSincronizacionAutomatica() {
    _syncTimer?.cancel();
    if (!habilitarMonitorAutomatico || esModoSoloLocal) return;
    // MEJ-11: Respaldo pasivo cada 2 minutos solo para fincas con cuenta en Nube
    _syncTimer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (!esModoSoloLocal && (repo.cantidadColaPendiente > 0 || !enLinea)) {
        verificarYSincronizarEnSegundoPlano();
      }
    });
  }

  /// Disparado automáticamente por WidgetsBindingObserver al volver la app a primer plano (MEJ-11).
  void onAppResumed() {
    if (!habilitarMonitorAutomatico ||
        !onboardingCompletado ||
        esModoSoloLocal) {
      return;
    }
    unawaited(verificarYSincronizarEnSegundoPlano());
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
        if (!esModoSoloLocal) {
          unawaited(verificarYSincronizarEnSegundoPlano());
        }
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
    lotes = await repo.leerLotesCacheados();
    torosInseminacion = await repo.leerTorosIaCacheados();
    final cuentas = await repo.leerCuentasLocales();
    directorioUsuarios = cuentas.map((c) => c.usuario).toList();
    historialSanidad = await repo.leerSanidadCacheada();
    historialOrdenos = await repo.leerOrdenosCacheados();
    historialPesajes = await repo.leerPesajesCacheados();
    historialReproduccion = await repo.leerReproduccionCacheada();
    litrosDisponiblesTanque = await repo.leerLitrosTanqueCache() ??
        (await repo.leerResumenAdminCacheado())?.lecheEnTanqueLitros ??
        0.0;
    if (esAdmin) {
      historialVentasCanal = await repo.leerVentasCanalCacheadas();
      historialMuertes = await repo.leerMuertesCacheadas();
      historialVentasLeche = await repo.leerVentasLecheCacheadas();
      libroFinanciero = await repo.leerFinanzasCacheadas();
      resumenFinanciero = await repo.construirResumenFinancieroLocal();
      historialAuditoria = await repo.construirAuditoriaCombinadaLocal(
        usuarioActual: usuarioActual,
      );
      resumenAdmin = await repo.construirResumenLocalActual();
    }
    notifyListeners();
  }

  /// Sincroniza en segundo plano únicamente si la finca ya cuenta con respaldo en Nube.
  /// En Modo SOLO_LOCAL jamás sube nada sin que el usuario cree primero su cuenta verificada.
  Future<int> verificarYSincronizarEnSegundoPlano() async {
    if (esModoSoloLocal ||
        pausaManualSinSenal ||
        _sincronizandoFondo ||
        !onboardingCompletado) {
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
    if (!sesionAutenticada ||
        !enLinea ||
        pausaManualSinSenal ||
        esModoSoloLocal) {
      return;
    }
    try {
      final (cfg, listaRazas, listaLotes, listaTorosIa) =
          await repo.sincronizarCacheDesdeServidor();
      configuracion = cfg;
      razas = listaRazas;
      lotes = listaLotes;
      torosInseminacion = listaTorosIa;

      // MEJ-11: Paralelizar descargas independientes con Future.wait para reducir latencia WAN
      final baseResults = await Future.wait<dynamic>([
        repo.api.obtenerConfiguracion(),
        repo.api.listarEventosSanitarios(),
        repo.api.listarOrdenos(),
        repo.api.listarPesajes(),
        repo.api.listarEventosReproductivos(),
      ]);

      final (_, dispTanque) = baseResults[0] as (ConfiguracionFinca, double);
      final sanRemoto = baseResults[1] as List<EventoSanitarioItem>;
      final ordRemoto = baseResults[2] as List<RegistroOrdenoItem>;
      final pesRemoto = baseResults[3] as List<RegistroPesajeItem>;
      final repRemoto = baseResults[4] as List<EventoReproductivoItem>;

      litrosDisponiblesTanque = dispTanque;
      historialSanidad = sanRemoto;
      historialOrdenos = ordRemoto;
      historialPesajes = pesRemoto;
      historialReproduccion = repRemoto;

      await Future.wait([
        repo.guardarLitrosTanqueCache(dispTanque),
        repo.guardarSanidadCache(sanRemoto),
        repo.guardarOrdenosCache(ordRemoto),
        repo.guardarPesajesCache(pesRemoto),
        repo.guardarReproduccionCache(repRemoto),
      ]);

      if (esAdmin) {
        final adminResults = await Future.wait<dynamic>([
          repo.api.obtenerResumenRapidoAdmin(),
          repo.api.listarUsuarios(),
          repo.api.listarVentasCanal(),
          repo.api.listarVentasLeche(),
          repo.api.obtenerFinanzasResumenYLibro(),
          repo.api.consultarHistorialAuditoria(),
          repo.api.listarAnimalesFallecidos(),
        ]);

        final resumenRemoto = adminResults[0] as ResumenEjecutivoAdmin;
        final remotos = adminResults[1] as List<UsuarioSistema>;
        final ventasRemotas = adminResults[2] as List<VentaCanalRegistro>;
        final ventasLecheRemotas = adminResults[3] as List<VentaLecheRegistro>;
        final (finKpis, finTxs) = adminResults[4]
            as (ResumenFinancieroKpis, List<TransaccionFinancieraItem>);
        final audRemota = adminResults[5] as List<RegistroAuditoriaItem>;
        final muertesRemotas = adminResults[6] as List<RegistroMuerteAnimal>;

        resumenAdmin = resumenRemoto;
        directorioUsuarios = remotos;
        historialVentasCanal = ventasRemotas;
        historialMuertes = muertesRemotas;
        historialVentasLeche = ventasLecheRemotas;
        resumenFinanciero = finKpis;
        libroFinanciero = finTxs;

        await Future.wait([
          repo.guardarResumenAdminCache(resumenRemoto),
          repo.guardarVentasCanalCache(ventasRemotas),
          repo.guardarMuertesCache(muertesRemotas),
          repo.guardarVentasLecheCache(ventasLecheRemotas),
          repo.guardarFinanzasCache(finTxs),
          repo.guardarAuditoriaCache(audRemota),
        ]);
        historialAuditoria = await repo.construirAuditoriaCombinadaLocal(
          usuarioActual: usuarioActual,
        );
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

  // --- Verificación en vivo de disponibilidad global de @usuario ---

  Future<(bool, String)> verificarDisponibilidadUsuarioNube(
    String login,
  ) async {
    final clean = login.trim().toLowerCase().replaceAll(' ', '');
    if (clean.length < 3) {
      return (
        false,
        'El nombre de usuario debe tener al menos 3 caracteres sin espacios.',
      );
    }
    try {
      final salud = await repo.api.verificarSaludServidor();
      if (!salud) {
        return (
          false,
          'No hay conexión con el servidor en la nube. Conéctate a internet para verificar disponibilidad.',
        );
      }
      return await repo.api.verificarDisponibilidadUsuario(clean);
    } on ApiException catch (e) {
      return (false, e.message);
    } catch (_) {
      return (
        false,
        'No se pudo conectar al servidor para comprobar el nombre de usuario.',
      );
    }
  }

  // --- Acciones del Asistente de Configuración Inicial (Primera Vez) ---

  /// Opción Nube: Verifica disponibilidad global del @usuario, crea finca aislada (id_finca) y respalda en Render/SQLite Cloud.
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
          'No se pudo conectar al servidor en la nube. Verifica tu conexión a internet o regresa al Paso 1 para usar Modo Local.';
      return false;
    } finally {
      cargando = false;
      notifyListeners();
    }
  }

  /// Opción Modo Local Puro (Sin Cuenta): No pide usuario ni contraseña; guarda la finca localmente en el teléfono.
  Future<void> finalizarOnboardingSoloLocal({
    required ConfiguracionFinca datosFinca,
  }) async {
    cargando = true;
    mensajeError = null;
    notifyListeners();
    try {
      final user = await repo.completarOnboardingSoloLocal(
        configuracion: datosFinca,
      );
      onboardingCompletado = true;
      modoPreferido = 'SOLO_LOCAL';
      usuarioActual = user;
      enLinea = false;
      pausaManualSinSenal = false;
      moduloActual = ModuloActivo.inicioAdmin;
      _syncTimer?.cancel();
      await cargarDatosLocalesInmediatos();
    } finally {
      cargando = false;
      notifyListeners();
    }
  }

  /// Flujo offline con cuenta local precreada (usado en pruebas offline multi-rol sin servidor).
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
      unawaited(verificarYSincronizarEnSegundoPlano());
    } finally {
      cargando = false;
      notifyListeners();
    }
  }

  /// Puente Voluntario SOLO_LOCAL -> NUBE:
  /// Crea una cuenta verificada con conexión a internet y sube todos los registros locales acumulados.
  Future<(bool, int)> activarNubeDesdeModoLocal({
    required String nombreCompleto,
    required String cedulaTelefono,
    required String cargoFinca,
    required String identificadorAcceso,
    required String credencial,
  }) async {
    cargando = true;
    mensajeError = null;
    notifyListeners();
    try {
      final (user, subidos) = await repo.migrarFincaLocalANube(
        nombreCompleto: nombreCompleto,
        cedulaTelefono: cedulaTelefono,
        cargoFinca: cargoFinca,
        identificadorAcceso: identificadorAcceso,
        credencial: credencial,
      );
      onboardingCompletado = true;
      modoPreferido = 'NUBE';
      usuarioActual = user;
      enLinea = true;
      pausaManualSinSenal = false;
      await cargarDatosLocalesInmediatos();
      await refrescarDatosDesdeServidorSilencioso();
      _iniciarMonitorSincronizacionAutomatica();
      return (true, subidos);
    } on ApiException catch (e) {
      mensajeError = e.message;
      return (false, 0);
    } catch (_) {
      mensajeError =
          'No se pudo conectar al servidor en la nube para crear tu cuenta.';
      return (false, 0);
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
          'No se pudo conectar al servidor en la nube para vincular este teléfono.';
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
        permitirRed: _permitirRedOperativa,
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
    if (esModoSoloLocal) return;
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
    final permitidoOperador = destino == ModuloActivo.terminalOperador ||
        destino == ModuloActivo.ganadoCenso ||
        destino == ModuloActivo.sanidadRetiros ||
        destino == ModuloActivo.ordenoTanque ||
        destino == ModuloActivo.pesajeCarne ||
        destino == ModuloActivo.reproduccionPartos;
    if (!esAdmin && !permitidoOperador) {
      moduloActual = ModuloActivo.terminalOperador;
    } else {
      moduloActual = destino;
    }
    notifyListeners();
    cargarDatosLocalesInmediatos();
    if (enLinea && _permitirRedOperativa) {
      refrescarDatosDesdeServidorSilencioso();
    }
  }

  Future<void> refrescarVistaActual() async {
    await cargarDatosLocalesInmediatos();
    if (_permitirRedOperativa) {
      await verificarYSincronizarEnSegundoPlano();
    }
  }

  Future<String> alternarConectividad() async {
    if (esModoSoloLocal) {
      return '📱 Estás en Modo Local (sin cuenta). Usa "☁️ Crear Cuenta / Pasar a la Nube" para respaldar tus datos en internet.';
    }
    if (!pausaManualSinSenal && enLinea) {
      pausaManualSinSenal = true;
      enLinea = false;
      await cargarDatosLocalesInmediatos();
      return '🟠 Modo Sin Señal activado: todo cambio se guarda en el teléfono y se subirá al reconectar.';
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
        return '📱 Sin conexión al servidor por ahora: trabajando offline (se sincronizará automáticamente cuando vuelva el internet).';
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

    if (_permitirRedOperativa && await repo.api.verificarSaludServidor()) {
      enLinea = true;
      final subidos = await sincronizarColaAhora();
      return '✅ Ordeño de #$numeroAnimal ($litros L) guardado y sincronizado en la Base de Datos ($subidos enviado).';
    }
    enLinea = false;
    notifyListeners();
    return esModoSoloLocal
        ? '📥 Guardado localmente en este teléfono.'
        : '📥 Guardado en el teléfono (Cola Local FIFO). Se enviará automáticamente cuando haya internet.';
  }

  Future<int> sincronizarColaAhora() async {
    if (esModoSoloLocal) return 0;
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

  // --- Operaciones Administrativas ---

  Future<void> cargarDirectorioUsuarios() async {
    await cargarDatosLocalesInmediatos();
    if (_permitirRedOperativa && esAdmin) {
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
      permitirRed: _permitirRedOperativa,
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
      permitirRed: _permitirRedOperativa,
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
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    return sincronizadoYa;
  }

  Future<bool> guardarParametrosFinca(ConfiguracionFinca nuevaCfg) async {
    final sincronizadoYa = await repo.guardarParametrosFincaLocalYRemoto(
      nuevaCfg,
      permitirRed: _permitirRedOperativa,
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
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return sincronizadoYa;
  }

  // --- Operaciones del Módulo 2: Ganado (Censo, Hoja de Vida y Venta en Canal) ---

  void actualizarBusquedaCenso(String q) {
    busquedaCenso = q;
    notifyListeners();
  }

  void seleccionarChipCenso(String chip) {
    filtroChipCenso = chip;
    if (chip == 'TODAS') {
      busquedaCenso = '';
    }
    notifyListeners();
  }

  void seleccionarLoteCenso(String? idLote) {
    filtroLoteCenso = idLote;
    notifyListeners();
  }

  void alternarOrdenNumeroCenso({bool? descendente}) {
    ordenNumeroDescendente = descendente ?? !ordenNumeroDescendente;
    notifyListeners();
  }

  Future<(RegistroMuerteAnimal, bool)> registrarFallecimientoAnimal({
    required AnimalCache animal,
    required String fechaFallecimientoIso,
    required String causa,
    String? observaciones,
  }) async {
    final (reg, sincronizadoYa) = await repo.registrarFallecimientoLocalYRemoto(
      animal: animal,
      fechaFallecimientoIso: fechaFallecimientoIso,
      causa: causa,
      observaciones: observaciones,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (reg, sincronizadoYa);
  }

  Future<(LoteFinca, bool)> crearNuevoLote({
    required String nombreLote,
    String tipoLote = 'General',
    String? descripcion,
  }) async {
    final (lote, sincronizadoYa) = await repo.crearLoteLocalYRemoto(
      nombreLote: nombreLote,
      tipoLote: tipoLote,
      descripcion: descripcion,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (lote, sincronizadoYa);
  }

  Future<bool> asignarLoteAnimal({
    required AnimalCache animal,
    LoteFinca? loteDestino,
  }) async {
    final sincronizadoYa = await repo.asignarLoteAnimalLocalYRemoto(
      animal: animal,
      loteDestino: loteDestino,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return sincronizadoYa;
  }

  Future<(ToroInseminacion, bool)> crearToroInseminacion({
    required String codigoPajuela,
    required String nombreToro,
    required String raza,
    String? procedencia,
    int? dosisDisponibles,
  }) async {
    final (toro, sincronizadoYa) = await repo.crearToroIaLocalYRemoto(
      codigoPajuela: codigoPajuela,
      nombreToro: nombreToro,
      raza: raza,
      procedencia: procedencia,
      dosisDisponibles: dosisDisponibles,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (toro, sincronizadoYa);
  }

  Future<(AnimalCache, bool)> registrarAnimalCenso({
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
  }) async {
    final (creado, sincronizadoYa) = await repo.crearAnimalLocalYRemoto(
      numeroIdentificador: numeroIdentificador,
      hierro: hierro,
      nombreAlias: nombreAlias,
      sexo: sexo,
      fechaNacimiento: fechaNacimiento,
      raza: raza,
      lote: lote,
      proposito: proposito,
      condicionFisiologica: condicionFisiologica,
      estaPrenada: estaPrenada,
      fechaUltimoServicio: fechaUltimoServicio,
      tipoServicioActual: tipoServicioActual,
      padroteServicio: padroteServicio,
      toroInseminacion: toroInseminacion,
      fechaUltimoParto: fechaUltimoParto,
      numeroMadre: numeroMadre,
      numeroPadre: numeroPadre,
      pesoActualKg: pesoActualKg,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (creado, sincronizadoYa);
  }

  Future<HojaVidaAnimal> consultarHojaVidaAnimal(AnimalCache animal) {
    return repo.obtenerHojaVidaCompleta(
      animal,
      permitirRed: _permitirRedOperativa,
    );
  }

  Future<(VentaCanalRegistro, bool)> liquidarVentaCanal({
    required AnimalCache animal,
    required String fechaBeneficio,
    required double pesoVivoKg,
    required double rendimientoCanalPct,
    required double precioKg,
    required String compradorMatadero,
  }) async {
    final (venta, sincronizadoYa) = await repo.registrarVentaCanalLocalYRemota(
      animal: animal,
      fechaBeneficio: fechaBeneficio,
      pesoVivoKg: pesoVivoKg,
      rendimientoCanalPct: rendimientoCanalPct,
      precioKg: precioKg,
      compradorMatadero: compradorMatadero,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (venta, sincronizadoYa);
  }

  // --- Operaciones del Sprint 3: Sanidad (Módulo 4) + Ordeño/Tanque y Pesaje (Módulo 3) ---

  Future<(List<EventoSanitarioItem>, bool)> registrarEventoSanitario({
    required List<AnimalCache> animalesTratados,
    required String tipoEvento,
    required String productoUsado,
    required int diasRetiroLeche,
    required int diasRetiroCarne,
    required String fechaAplicacionIso,
    String? dosisVia,
    String? responsableSanitario,
  }) async {
    final (creados, sincronizadoYa) = await repo.registrarSanidadLocalYRemota(
      animalesTratados: animalesTratados,
      tipoEvento: tipoEvento,
      productoUsado: productoUsado,
      diasRetiroLeche: diasRetiroLeche,
      diasRetiroCarne: diasRetiroCarne,
      fechaAplicacionIso: fechaAplicacionIso,
      dosisVia: dosisVia,
      responsableSanitario:
          responsableSanitario ?? usuarioActual?.nombreCompleto,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (creados, sincronizadoYa);
  }

  Future<(RegistroOrdenoItem, bool)> registrarOrdenoIndividual({
    required AnimalCache animal,
    required String jornada,
    required double cantidadLitros,
  }) async {
    final (item, sincronizadoYa) =
        await repo.registrarOrdenoIndividualLocalYRemoto(
      animal: animal,
      jornada: jornada,
      cantidadLitros: cantidadLitros,
      nombreAutor: usuarioActual?.nombreCompleto,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (item, sincronizadoYa);
  }

  Future<(int, double, double, bool)> registrarOrdenoPorLote({
    required Map<AnimalCache, double> litrosPorVaca,
    required String jornada,
  }) async {
    final (proc, aptos, descarte, sincronizadoYa) =
        await repo.registrarOrdenoLoteLocalYRemoto(
      litrosPorVaca: litrosPorVaca,
      jornada: jornada,
      nombreAutor: usuarioActual?.nombreCompleto,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (proc, aptos, descarte, sincronizadoYa);
  }

  Future<(VentaLecheRegistro, bool)> despacharVentaLeche({
    required String fechaDespachoIso,
    required double litrosVendidos,
    required double precioUnitarioLitro,
    required String compradorDestino,
  }) async {
    if (!esAdmin) {
      throw const ApiException(
        'El despacho comercial del tanque es exclusivo del Administrador.',
      );
    }
    final (venta, sincronizadoYa) = await repo.registrarVentaLecheLocalYRemota(
      fechaDespachoIso: fechaDespachoIso,
      litrosVendidos: litrosVendidos,
      precioUnitarioLitro: precioUnitarioLitro,
      compradorDestino: compradorDestino,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (venta, sincronizadoYa);
  }

  Future<(RegistroPesajeItem, String?, bool)> registrarPesajeManga({
    required AnimalCache animal,
    required double nuevoPesoKg,
    required String fechaPesajeIso,
  }) async {
    final (pesaje, sugerencia, sincronizadoYa) =
        await repo.registrarPesajeLocalYRemoto(
      animal: animal,
      nuevoPesoKg: nuevoPesoKg,
      fechaPesajeIso: fechaPesajeIso,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (pesaje, sugerencia, sincronizadoYa);
  }

  // --- Operaciones del Sprint 4: Gestión Reproductiva y Partos con Alta Automática de Cría (Módulo 5) ---

  Future<(EventoReproductivoItem, AnimalCache?, bool)>
      registrarEventoReproductivo({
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
  }) async {
    final (evento, criaCreada, sincronizadoYa) =
        await repo.registrarEventoReproductivoLocalYRemoto(
      hembra: hembra,
      tipoEvento: tipoEvento,
      tipoServicio: tipoServicio,
      machoReproductor: machoReproductor,
      toroInseminacion: toroInseminacion,
      codigoPajuelaToroExterno: codigoPajuelaToroExterno,
      fechaEventoIso: fechaEventoIso,
      resultado: resultado,
      observaciones: observaciones,
      datosCria: datosCria,
      nombreAutor: usuarioActual?.nombreCompleto,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (evento, criaCreada, sincronizadoYa);
  }

  // --- Operaciones del Sprint 5: Caja/Costos (Módulo 6) y Auditoría Inmutable (Módulo 7) ---

  Future<(TransaccionFinancieraItem, bool)> registrarTransaccionFinanciera({
    required String tipoMovimiento,
    required String categoria,
    required double monto,
    required String fechaTransaccionIso,
    required String descripcion,
  }) async {
    if (!esAdmin) {
      throw const ApiException(
        'Acceso denegado: el control financiero y de costos es exclusivo del Administrador.',
      );
    }
    final (item, sincronizadoYa) =
        await repo.registrarTransaccionFinancieraLocalYRemota(
      tipoMovimiento: tipoMovimiento,
      categoria: categoria,
      monto: monto,
      fechaTransaccionIso: fechaTransaccionIso,
      descripcion: descripcion,
      nombreAutor: usuarioActual?.nombreCompleto,
      permitirRed: _permitirRedOperativa,
    );
    enLinea = sincronizadoYa;
    await cargarDatosLocalesInmediatos();
    if (sincronizadoYa) {
      await refrescarDatosDesdeServidorSilencioso();
    }
    return (item, sincronizadoYa);
  }
}
