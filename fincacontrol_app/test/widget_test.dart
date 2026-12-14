import 'package:fincacontrol_app/data/repositories/finca_repository.dart';
import 'package:fincacontrol_app/data/services/api_service.dart';
import 'package:fincacontrol_app/data/services/local_sqlite_service.dart';
import 'package:fincacontrol_app/domain/models/app_models.dart';
import 'package:fincacontrol_app/main.dart';
import 'package:fincacontrol_app/ui/view_models/app_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'Primera apertura (Play Store) muestra Configuración Inicial y no Login',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final repo = FincaRepository(
      api: ApiService(initialBaseUrl: 'http://127.0.0.1:59999'),
      localDb: LocalSqliteService(usarMemoria: true),
    );
    final vm = AppViewModel(repo: repo, habilitarMonitorAutomatico: false);
    await vm.inicializar();

    await tester.pumpWidget(FincaControlApp(vm: vm));
    expect(
      find.text('CONFIGURACIÓN INICIAL • PASO 1 DE 3'),
      findsOneWidget,
    );
    expect(find.text('1. Crea tu Cuenta Principal'), findsOneWidget);
    expect(find.textContaining('ENTRAR CON 1 TOQUE'), findsNothing);
  });

  testWidgets(
      'Flujo completo en Modo Local: Onboarding -> App -> Logout -> Login Offline sin internet',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final repo = FincaRepository(
      api: ApiService(initialBaseUrl: 'http://127.0.0.1:59999'),
      localDb: LocalSqliteService(usarMemoria: true),
    );
    final vm = AppViewModel(repo: repo, habilitarMonitorAutomatico: false);
    await vm.inicializar();

    await vm.finalizarOnboardingEnModoLocal(
      nombreCompleto: 'José Chacón',
      cedulaTelefono: 'V-25000000',
      cargoFinca: 'Propietario',
      identificadorAcceso: 'jchacon',
      credencial: 'claveSegura26',
      datosFinca: const ConfiguracionFinca(
        nombreFinca: 'Agropecuaria El Samán',
        hierroOficial: 'AES',
        propositoPrincipal: 'Doble Propósito',
        ubicacion: 'Zulia',
        capacidadTanqueLitros: 2500,
        precioRefLeche: 0.50,
        precioRefCarneKg: 1.95,
      ),
    );

    expect(vm.requiereConfiguracionInicial, isFalse);
    expect(vm.sesionAutenticada, isTrue);
    expect(vm.colaPendienteCount, 1);
    expect(vm.colaPendiente.first.tipoOperacion, 'BOOTSTRAP_INICIAL');

    await vm.cerrarSesion();
    await tester.pumpWidget(FincaControlApp(vm: vm));
    expect(find.text('Iniciar Sesión'), findsOneWidget);
    expect(find.text('Agropecuaria El Samán'), findsOneWidget);

    final okOffline = await vm.login('jchacon', 'claveSegura26');
    expect(okOffline, isTrue);
    expect(vm.sesionAutenticada, isTrue);
    expect(vm.usuarioActual?.nombreCompleto, 'José Chacón');
  });

  test(
      'Sprint 2 (Módulo 2): Reglas zootécnicas de preñez, unicidad O(1), genealogía y liberación de N° ID en Canal',
      () async {
    SharedPreferences.setMockInitialValues({});
    final repo = FincaRepository(
      api: ApiService(initialBaseUrl: 'http://127.0.0.1:59999'),
      localDb: LocalSqliteService(usarMemoria: true),
    );
    final vm = AppViewModel(repo: repo, habilitarMonitorAutomatico: false);
    await vm.inicializar();
    await vm.finalizarOnboardingEnModoLocal(
      nombreCompleto: 'Admin Finca',
      cedulaTelefono: '',
      cargoFinca: 'Propietario',
      identificadorAcceso: 'dueno',
      credencial: '123456',
      datosFinca: const ConfiguracionFinca(
        nombreFinca: 'Hato San Miguel',
        hierroOficial: 'HSM',
        propositoPrincipal: 'Doble Propósito',
        ubicacion: 'Perijá',
        capacidadTanqueLitros: 2000,
        precioRefLeche: 0.45,
        precioRefCarneKg: 2.00,
      ),
    );

    // 1. Reglas zootécnicas de preñez
    expect(ReglasZootecnicas.admitePrenez('Macho', 'Toro Reproductor'), isFalse);
    expect(ReglasZootecnicas.admitePrenez('Hembra', 'Becerra'), isFalse);
    expect(
      ReglasZootecnicas.normalizarPrenez(
        sexo: 'Hembra',
        condicion: 'Vaca seca',
        valorSolicitado: false,
      ),
      isTrue,
    );

    final razaCarora = vm.razas.first;

    // 2. Alta de madre #042 y cría #105 vinculada por N° Identificador
    final (madre, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '042',
      hierro: '',
      nombreAlias: 'Mariposa',
      sexo: 'Hembra',
      raza: razaCarora,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Vaca parida',
      estaPrenada: false,
      pesoActualKg: 460,
    );
    expect(madre.hierro, 'HSM');

    // Rechaza duplicado activo #042 en O(1)
    expect(
      () => vm.registrarAnimalCenso(
        numeroIdentificador: '042',
        hierro: 'HSM',
        nombreAlias: 'Duplicada',
        sexo: 'Hembra',
        raza: razaCarora,
        proposito: 'Leche',
        condicionFisiologica: 'Novilla de vientre',
        estaPrenada: false,
        pesoActualKg: 350,
      ),
      throwsA(isA<ApiException>()),
    );

    final (cria, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '105',
      hierro: 'HSM',
      nombreAlias: 'Lucero',
      sexo: 'Macho',
      raza: razaCarora,
      proposito: 'Carne',
      condicionFisiologica: 'Maute',
      estaPrenada: true, // Debe forzarse a false por ser Macho
      numeroMadre: '042',
      pesoActualKg: 280,
    );
    expect(cria.estaPrenada, isFalse);

    // 3. Hoja de vida resuelve nombre de la madre en O(1)
    final hojaCria = await vm.consultarHojaVidaAnimal(cria);
    expect(hojaCria.nombreMadre, 'Mariposa');

    // 4. Bloqueo sanitario si tiene retiro de carne activo
    final animalBloqueado = AnimalCache(
      idAnimal: 'ani-retiro',
      numeroIdentificador: '999',
      hierro: 'HSM',
      nombreAlias: 'Medicado',
      sexo: 'Macho',
      nombreRaza: 'Brahman',
      condicionFisiologica: 'Novillo / Torete',
      estaPrenada: false,
      ultimoPesoKg: 450,
      retiroCarneHasta: '2099-12-31',
      enRetiroLeche: false,
      enRetiroCarne: true,
    );
    expect(
      () => vm.liquidarVentaCanal(
        animal: animalBloqueado,
        fechaBeneficio: '2026-12-06',
        pesoVivoKg: 450,
        rendimientoCanalPct: 53,
        precioKg: 2.0,
        compradorMatadero: 'Frigorífico',
      ),
      throwsA(isA<ApiException>()),
    );

    // 5. Venta en canal de #105 libera su N° Identificador y acredita ingreso
    final (venta, _) = await vm.liquidarVentaCanal(
      animal: cria,
      fechaBeneficio: '2026-12-06',
      pesoVivoKg: 300,
      rendimientoCanalPct: 53,
      precioKg: 2.0,
      compradorMatadero: 'Frigorífico Zulia',
    );
    expect(venta.montoTotal, 600.0);
    expect(venta.idNumeroLiberado, '105');
    expect(vm.repo.obtenerAnimalPorNumeroO1('105'), isNull);

    // Ahora el N° #105 liberado puede reutilizarse en una nueva cría sin error
    final (reutilizado, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '105',
      hierro: 'HSM',
      nombreAlias: 'Nueva Cría',
      sexo: 'Hembra',
      raza: razaCarora,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Becerra',
      estaPrenada: false,
      pesoActualKg: 36,
    );
    expect(reutilizado.nombreAlias, 'Nueva Cría');
  });

  test(
      'Sprint 3 (Módulos 3 y 4): Retiro sanitario bloquea leche a descarte, despacho de tanque y cálculo de GDP',
      () async {
    SharedPreferences.setMockInitialValues({});
    final repo = FincaRepository(
      api: ApiService(initialBaseUrl: 'http://127.0.0.1:59999'),
      localDb: LocalSqliteService(usarMemoria: true),
    );
    final vm = AppViewModel(repo: repo, habilitarMonitorAutomatico: false);
    await vm.inicializar();
    await vm.finalizarOnboardingEnModoLocal(
      nombreCompleto: 'Admin Finca',
      cedulaTelefono: '',
      cargoFinca: 'Propietario',
      identificadorAcceso: 'dueno',
      credencial: '123456',
      datosFinca: const ConfiguracionFinca(
        nombreFinca: 'Hato La Victoria',
        hierroOficial: 'HLV',
        propositoPrincipal: 'Doble Propósito',
        ubicacion: 'Zulia',
        capacidadTanqueLitros: 2000,
        precioRefLeche: 0.50,
        precioRefCarneKg: 2.00,
      ),
    );

    final raza = vm.razas.first;
    final (vacaSana, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '042',
      hierro: 'HLV',
      nombreAlias: 'Mariposa',
      sexo: 'Hembra',
      raza: raza,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Vaca parida',
      estaPrenada: false,
      pesoActualKg: 450,
    );
    final (vacaMedicada, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '104',
      hierro: 'HLV',
      nombreAlias: 'Canela',
      sexo: 'Hembra',
      raza: raza,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Vaca parida',
      estaPrenada: false,
      pesoActualKg: 430,
    );
    final (maute, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '201',
      hierro: 'HLV',
      nombreAlias: 'Campeón',
      sexo: 'Macho',
      raza: raza,
      proposito: 'Carne',
      condicionFisiologica: 'Maute',
      estaPrenada: false,
      pesoActualKg: 310,
    );

    // 1. Aplicar antibiótico con 7 días retiro leche y 28 días carne a #104
    final hoyIso = DateTime.now().toIso8601String().substring(0, 10);
    await vm.registrarEventoSanitario(
      animalesTratados: [vacaMedicada],
      tipoEvento: 'Antibiótico',
      productoUsado: 'Oxitetraciclina L.A.',
      diasRetiroLeche: 7,
      diasRetiroCarne: 28,
      fechaAplicacionIso: hoyIso,
    );
    expect(vm.repo.animalEnRetiroO1('104'), isTrue);

    // 2. Ordeño por lote: #042 (15 L aptos) y #104 (10 L en retiro -> Descarte)
    final (proc, aptos, descarte, _) = await vm.registrarOrdenoPorLote(
      litrosPorVaca: {vacaSana: 15.0, vacaMedicada: 10.0},
      jornada: 'Mañana',
    );
    expect(proc, 2);
    expect(aptos, 15.0);
    expect(descarte, 10.0);
    expect(vm.litrosDisponiblesTanque, 15.0);

    // 3. Despacho de leche valida stock y descuenta del tanque
    expect(
      () => vm.despacharVentaLeche(
        fechaDespachoIso: hoyIso,
        litrosVendidos: 25.0,
        precioUnitarioLitro: 0.50,
        compradorDestino: 'Receptora',
      ),
      throwsA(isA<ApiException>()),
    );

    final (ventaLeche, _) = await vm.despacharVentaLeche(
      fechaDespachoIso: hoyIso,
      litrosVendidos: 12.0,
      precioUnitarioLitro: 0.50,
      compradorDestino: 'Lácteos Zulia',
    );
    expect(ventaLeche.montoTotal, 6.0);
    expect(vm.litrosDisponiblesTanque, 3.0);

    // 4. Pesaje de #201 (310 -> 355 kg): GDP excelente + alerta transición Maute -> Novillo
    final (pesaje, sugerencia, _) = await vm.registrarPesajeManga(
      animal: maute,
      nuevoPesoKg: 355.0,
      fechaPesajeIso: hoyIso,
    );
    expect(pesaje.gdpKgDia, 1.5);
    expect(pesaje.desempeno, 'Excelente');
    expect(sugerencia, isNotNull);
    expect(vm.repo.obtenerAnimalPorNumeroO1('201')?.ultimoPesoKg, 355.0);
  });

  test('Modelo AnimalCache detecta correctamente bloqueo sanitario activo', () {
    final manana = DateTime.now()
        .add(const Duration(days: 3))
        .toIso8601String()
        .substring(0, 10);
    final vaca = AnimalCache.fromApiJson({
      'id_animal': 'ani-104',
      'numero_identificador': '104',
      'hierro': 'HE',
      'nombre_alias': 'Canela',
      'sexo': 'Hembra',
      'nombre_raza': 'Carora F1',
      'condicion_fisiologica': 'Vaca parida',
      'esta_prenada': 0,
      'peso_actual_kg': 440.0,
      'retiro_leche_hasta': manana,
    });
    expect(vaca.enRetiroLeche, isTrue);
    expect(vaca.tieneRetiroActivo, isTrue);
  });

  test(
      'Sprint 4 (Módulo 5): Alerta de endogamia, gestación (+283d/-60d), secado y parto con alta automática de cría',
      () async {
    SharedPreferences.setMockInitialValues({});
    final repo = FincaRepository(
      api: ApiService(initialBaseUrl: 'http://127.0.0.1:59999'),
      localDb: LocalSqliteService(usarMemoria: true),
    );
    final vm = AppViewModel(repo: repo, habilitarMonitorAutomatico: false);
    await vm.inicializar();
    await vm.finalizarOnboardingEnModoLocal(
      nombreCompleto: 'Admin Repro',
      cedulaTelefono: '',
      cargoFinca: 'Propietario',
      identificadorAcceso: 'adminrepro',
      credencial: '123456',
      datosFinca: const ConfiguracionFinca(
        nombreFinca: 'Finca El Samán',
        hierroOficial: 'FES',
        propositoPrincipal: 'Doble Propósito',
        ubicacion: 'Lara',
        capacidadTanqueLitros: 1500,
        precioRefLeche: 0.52,
        precioRefCarneKg: 2.10,
        diasGestacionRef: 283,
        diasAlertaSecado: 60,
      ),
    );

    final raza = vm.razas.first;
    final (toroPadre, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '800',
      hierro: 'FES',
      nombreAlias: 'Sultán',
      sexo: 'Macho',
      raza: raza,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Toro Reproductor',
      estaPrenada: false,
      pesoActualKg: 680,
    );
    final (toroApto, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '900',
      hierro: 'FES',
      nombreAlias: 'Centauro',
      sexo: 'Macho',
      raza: raza,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Toro Reproductor',
      estaPrenada: false,
      pesoActualKg: 650,
    );
    final (novilla, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '088',
      hierro: 'FES',
      nombreAlias: 'Estrellita',
      sexo: 'Hembra',
      raza: raza,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Novilla de vientre',
      estaPrenada: false,
      numeroPadre: '800',
      pesoActualKg: 365,
    );

    // 1. Verificación de alerta genealógica de consanguinidad por N° Identificador
    expect(
      EventoReproductivoItem.detectarRiesgoEndogamia(novilla, toroPadre),
      isNotNull,
    );
    expect(
      EventoReproductivoItem.detectarRiesgoEndogamia(novilla, toroApto),
      isNull,
    );

    // 2. Servicio / Monta proyecta gestación (+283d) y secado (-60d)
    final (evMonta, _, _) = await vm.registrarEventoReproductivo(
      hembra: novilla,
      tipoEvento: 'Inseminación / Monta',
      machoReproductor: toroApto,
      fechaEventoIso: '2026-03-01',
      resultado: 'Servicio registrado (Gestación proyectada)',
    );
    expect(evMonta.fechaEstimadaParto, '2026-12-09');
    expect(evMonta.fechaAlertaSecado, '2026-10-10');
    expect(vm.repo.obtenerAnimalPorNumeroO1('088')?.estaPrenada, isTrue);

    // 3. Secado actualiza condición fisiológica a Vaca seca
    await vm.registrarEventoReproductivo(
      hembra: vm.repo.obtenerAnimalPorNumeroO1('088')!,
      tipoEvento: 'Secado',
      fechaEventoIso: '2026-10-10',
      resultado: 'Secado pre-parto iniciado (Vaca seca)',
    );
    expect(
      vm.repo.obtenerAnimalPorNumeroO1('088')?.condicionFisiologica,
      'Vaca seca',
    );

    // 4. Parto con alta automática de cría: madre pasa a Vaca parida y cría entra al padrón
    final (evParto, criaNacida, _) = await vm.registrarEventoReproductivo(
      hembra: vm.repo.obtenerAnimalPorNumeroO1('088')!,
      tipoEvento: 'Parto',
      machoReproductor: toroApto,
      fechaEventoIso: '2026-12-06',
      resultado: 'Parto eutócico normal',
      datosCria: DatosCriaDraft(
        numeroIdentificador: '305',
        hierro: 'FES',
        nombreAlias: 'Alborada',
        sexo: 'Hembra',
        idRaza: raza.idRaza,
        nombreRaza: raza.nombreRaza,
        pesoNacerKg: 33.5,
      ),
    );

    expect(evParto.numeroCria, '305');
    expect(criaNacida, isNotNull);

    final madrePostParto = vm.repo.obtenerAnimalPorNumeroO1('088')!;
    expect(madrePostParto.condicionFisiologica, 'Vaca parida');
    expect(madrePostParto.estaPrenada, isFalse);

    final criaEnPadron = vm.repo.obtenerAnimalPorNumeroO1('305')!;
    expect(criaEnPadron.nombreAlias, 'Alborada');
    expect(criaEnPadron.condicionFisiologica, 'Becerra');
    expect(criaEnPadron.numeroMadre, '088');
    expect(criaEnPadron.numeroPadre, '900');
  });

  testWidgets(
      'Vista de Operador renderiza las 4 tarjetas de Acciones de Faena sin errores visuales',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    final repo = FincaRepository(
      api: ApiService(initialBaseUrl: 'http://127.0.0.1:59999'),
      localDb: LocalSqliteService(usarMemoria: true),
    );
    final vm = AppViewModel(repo: repo, habilitarMonitorAutomatico: false);
    await vm.inicializar();
    await vm.finalizarOnboardingEnModoLocal(
      nombreCompleto: 'Admin',
      cedulaTelefono: '',
      cargoFinca: 'Propietario',
      identificadorAcceso: 'admin',
      credencial: '123456',
      datosFinca: const ConfiguracionFinca(
        nombreFinca: 'Hato Test',
        hierroOficial: 'HT',
        propositoPrincipal: 'Doble Propósito',
        ubicacion: 'Zulia',
        capacidadTanqueLitros: 1000,
        precioRefLeche: 0.50,
        precioRefCarneKg: 2.00,
      ),
    );
    await vm.crearNuevoUsuario(
      nombreCompleto: 'Pedro Vaquero',
      cedulaTelefono: '',
      cargoFinca: 'Ordeñador',
      identificadorAcceso: 'pedro',
      pin: '1111',
      rol: RolUsuario.operador,
    );
    await vm.cerrarSesion();
    await vm.login('pedro', '1111');

    await tester.pumpWidget(FincaControlApp(vm: vm));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('⚡ Acciones de Faena en Campo'), findsOneWidget);
    expect(find.text('Registrar Ordeño Diario'), findsOneWidget);
    expect(find.text('Registrar Pesaje en Manga'), findsOneWidget);
    expect(find.text('Sanidad y Tiempos de Retiro'), findsOneWidget);
    expect(find.text('Reproducción y Partos'), findsOneWidget);
  });

  test(
      'Sprint 5 (Módulos 6 y 7): Flujo de caja, costo directo \$/L, auditoría inmutable y bloqueo RBAC a Operador',
      () async {
    SharedPreferences.setMockInitialValues({});
    final repo = FincaRepository(
      api: ApiService(initialBaseUrl: 'http://127.0.0.1:59999'),
      localDb: LocalSqliteService(usarMemoria: true),
    );
    final vm = AppViewModel(repo: repo, habilitarMonitorAutomatico: false);
    await vm.inicializar();
    await vm.finalizarOnboardingEnModoLocal(
      nombreCompleto: 'Admin Finanzas',
      cedulaTelefono: '',
      cargoFinca: 'Propietario',
      identificadorAcceso: 'adminfin',
      credencial: '123456',
      datosFinca: const ConfiguracionFinca(
        nombreFinca: 'Hato Rentable',
        hierroOficial: 'HR',
        propositoPrincipal: 'Doble Propósito',
        ubicacion: 'Zulia',
        capacidadTanqueLitros: 2000,
        precioRefLeche: 0.50,
        precioRefCarneKg: 2.00,
      ),
    );

    final raza = vm.razas.first;
    final hoyIso = DateTime.now().toIso8601String().substring(0, 10);
    final (vaca, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '010',
      hierro: 'HR',
      nombreAlias: 'Lucero',
      sexo: 'Hembra',
      raza: raza,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Vaca parida',
      estaPrenada: false,
      pesoActualKg: 460,
    );

    // 1. Ordeñar 20 L aptos y despachar 15 L a $0.50/L ($7.50 acreditado automático en caja)
    await vm.registrarOrdenoIndividual(
      animal: vaca,
      jornada: 'Mañana',
      cantidadLitros: 20.0,
    );
    await vm.despacharVentaLeche(
      fechaDespachoIso: hoyIso,
      litrosVendidos: 15.0,
      precioUnitarioLitro: 0.50,
      compradorDestino: 'Quesera Central',
    );

    // 2. Registrar gasto operativo directo de $4.00
    await vm.registrarTransaccionFinanciera(
      tipoMovimiento: 'Egreso',
      categoria: 'Alimentación y Suplementos',
      monto: 4.00,
      fechaTransaccionIso: hoyIso,
      descripcion: 'Saco de sal mineralizada',
    );

    expect(vm.resumenFinanciero.totalIngresos, 7.50);
    expect(vm.resumenFinanciero.totalEgresos, 4.00);
    expect(vm.resumenFinanciero.utilidadNeta, 3.50);
    expect(vm.resumenFinanciero.totalLitrosProducidos, 20.0);
    expect(vm.resumenFinanciero.costoDirectoPorLitro, 0.20);
    expect(vm.libroFinanciero.length, 2);

    // 3. Bitácora de auditoría refleja acciones pendientes en modo local
    expect(vm.historialAuditoria, isNotEmpty);
    expect(
      vm.historialAuditoria.any((e) => e.modulo == 'Finanzas'),
      isTrue,
    );

    // 4. Control RBAC estricto: un Operador no puede entrar a Finanzas ni Auditoría
    await vm.crearNuevoUsuario(
      nombreCompleto: 'Carlos Peón',
      cedulaTelefono: '',
      cargoFinca: 'Ordeñador',
      identificadorAcceso: 'carlos',
      pin: '2222',
      rol: RolUsuario.operador,
    );
    await vm.cerrarSesion();
    await vm.login('carlos', '2222');

    vm.navegarA(ModuloActivo.finanzasCaja);
    expect(vm.moduloActual, ModuloActivo.terminalOperador);
    vm.navegarA(ModuloActivo.auditoriaHistorial);
    expect(vm.moduloActual, ModuloActivo.terminalOperador);

    expect(
      () => vm.registrarTransaccionFinanciera(
        tipoMovimiento: 'Egreso',
        categoria: 'Otros Egresos',
        monto: 10.0,
        fechaTransaccionIso: hoyIso,
        descripcion: 'Intento no autorizado',
      ),
      throwsA(isA<ApiException>()),
    );
  });
}
