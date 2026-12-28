import 'package:fincacontrol_app/data/repositories/finca_repository.dart';
import 'package:fincacontrol_app/data/services/api_service.dart';
import 'package:fincacontrol_app/data/services/local_sqlite_service.dart';
import 'package:fincacontrol_app/data/services/secure_token_store.dart';
import 'package:fincacontrol_app/domain/models/app_models.dart';
import 'package:fincacontrol_app/main.dart';
import 'package:fincacontrol_app/ui/view_models/app_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppViewModel> _crearVmSoloLocalConDatos() async {
  SharedPreferences.setMockInitialValues({});
  final repo = FincaRepository(
    api: ApiService(initialBaseUrl: 'http://127.0.0.1:59999'),
    localDb: LocalSqliteService(usarMemoria: true),
    tokenStore: SecureTokenStore(usarMemoria: true),
  );
  final vm = AppViewModel(repo: repo, habilitarMonitorAutomatico: false);
  await vm.inicializar();
  await vm.finalizarOnboardingSoloLocal(
    datosFinca: const ConfiguracionFinca(
      nombreFinca: 'Hato QA Móvil',
      hierroOficial: 'HQM',
      propositoPrincipal: 'Doble Propósito',
      ubicacion: 'Zulia',
      capacidadTanqueLitros: 2000,
      precioRefLeche: 0.50,
      precioRefCarneKg: 2.00,
    ),
  );
  return vm;
}

void main() {
  testWidgets(
      'QA Móvil (360x800): Solo Local sin banner molesto, hoja Crear Cuenta al tocar Solo Local y animal sin nombre',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final vm = await _crearVmSoloLocalConDatos();

    // Registrar animal SIN nombre/alias (debe funcionar sin error)
    final (sinNombre, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '404',
      hierro: 'HQM',
      nombreAlias: '',
      sexo: 'Hembra',
      raza: vm.razas.first,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Vaca parida',
      estaPrenada: false,
      pesoActualKg: 430,
    );
    expect(sinNombre.numeroIdentificador, '404');
    expect(sinNombre.nombreAlias, isEmpty);

    await tester.pumpWidget(FincaControlApp(vm: vm));
    await tester.pumpAndSettle();

    // 1. No existe banner amarillo molesto en Modo Solo Local
    expect(find.textContaining('Modo Local (sin cuenta)'), findsNothing);
    expect(find.text('Solo Local'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 2. Al tocar la píldora "Solo Local" se abre la hoja de Crear Cuenta en la Nube
    await tester.tap(find.text('Solo Local'));
    await tester.pumpAndSettle();
    expect(find.text('☁️ Crear Cuenta y Pasar a la Nube'), findsOneWidget);
    final campoLogin = find.widgetWithText(
      TextField,
      'Elige tu Usuario Único *',
    );
    expect(campoLogin, findsOneWidget);
    expect(tester.getSize(campoLogin).width, greaterThan(200));
    // Tampoco debe existir botón de ajustes de URL del servidor
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
  });

  testWidgets(
      'QA Móvil (360x800): Renderizado de los 7 módulos (Admin) sin errores ni overflows',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final vm = await _crearVmSoloLocalConDatos();
    await vm.registrarAnimalCenso(
      numeroIdentificador: '101',
      hierro: 'HQM',
      nombreAlias: '',
      sexo: 'Hembra',
      raza: vm.razas.first,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Vaca parida',
      estaPrenada: false,
      pesoActualKg: 450,
    );

    await tester.pumpWidget(FincaControlApp(vm: vm));
    await tester.pumpAndSettle();

    final modulosAdmin = <ModuloActivo>[
      ModuloActivo.inicioAdmin,
      ModuloActivo.ganadoCenso,
      ModuloActivo.ordenoTanque,
      ModuloActivo.pesajeCarne,
      ModuloActivo.sanidadRetiros,
      ModuloActivo.reproduccionPartos,
      ModuloActivo.finanzasCaja,
      ModuloActivo.auditoriaHistorial,
      ModuloActivo.usuariosRoles,
      ModuloActivo.configuracionFinca,
    ];

    for (final modulo in modulosAdmin) {
      vm.navegarA(modulo);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Error de render/overflow en módulo $modulo',
      );
    }
  });

  testWidgets(
      'QA Móvil (360x800): LoginScreen no expone botón de URL de servidor y Operador renderiza sin errores',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    final repo = FincaRepository(
      api: ApiService(initialBaseUrl: 'http://127.0.0.1:59999'),
      localDb: LocalSqliteService(usarMemoria: true),
      tokenStore: SecureTokenStore(usarMemoria: true),
    );
    final vm = AppViewModel(repo: repo, habilitarMonitorAutomatico: false);
    await vm.inicializar();
    await vm.finalizarOnboardingEnModoLocal(
      nombreCompleto: 'Admin QA',
      cedulaTelefono: '',
      cargoFinca: 'Propietario',
      identificadorAcceso: 'adminqa',
      credencial: '123456',
      datosFinca: const ConfiguracionFinca(
        nombreFinca: 'Hato QA',
        hierroOficial: 'HQA',
        propositoPrincipal: 'Doble Propósito',
        ubicacion: 'Zulia',
        capacidadTanqueLitros: 1500,
        precioRefLeche: 0.50,
        precioRefCarneKg: 2.00,
      ),
    );
    await vm.crearNuevoUsuario(
      nombreCompleto: 'Luis Ordeñador',
      cedulaTelefono: '',
      cargoFinca: 'Ordeñador',
      identificadorAcceso: 'luisop',
      pin: '1111',
      rol: RolUsuario.operador,
    );

    // Cerrar sesión -> LoginScreen sin ícono de ajustes de servidor
    await vm.cerrarSesion();
    await tester.pumpWidget(FincaControlApp(vm: vm));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar Sesión'), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
    expect(tester.takeException(), isNull);

    // Iniciar sesión como Operador y recorrer sus módulos permitidos en 360x800
    expect(await vm.login('luisop', '1111'), isTrue);
    await tester.pumpAndSettle();
    for (final mod in [
      ModuloActivo.terminalOperador,
      ModuloActivo.ganadoCenso,
      ModuloActivo.ordenoTanque,
      ModuloActivo.pesajeCarne,
      ModuloActivo.sanidadRetiros,
      ModuloActivo.reproduccionPartos,
    ]) {
      vm.navegarA(mod);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Error en vista Operador para módulo $mod',
      );
    }
  });

  testWidgets(
      'QA Rev 4.0 (360x800): 10 categorías, Lotes, Toros IA, promoción Mauta>300kg->Novilla y Hoja de Vida clickeable',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    final repo = FincaRepository(
      api: ApiService(initialBaseUrl: 'http://127.0.0.1:59999'),
      localDb: LocalSqliteService(usarMemoria: true),
      tokenStore: SecureTokenStore(usarMemoria: true),
    );
    final vm = AppViewModel(repo: repo, habilitarMonitorAutomatico: false);
    await vm.inicializar();
    await vm.finalizarOnboardingSoloLocal(
      datosFinca: const ConfiguracionFinca(
        nombreFinca: 'Hato Rev4',
        hierroOficial: 'HR4',
        propositoPrincipal: 'Doble Propósito',
        ubicacion: 'Barinas',
        capacidadTanqueLitros: 1500,
        precioRefLeche: 0.50,
        precioRefCarneKg: 2.00,
      ),
    );

    final (lote, _) = await vm.crearNuevoLote(
      nombreLote: 'Potrero Maternidad',
      tipoLote: 'Maternidad',
    );
    final (toroIa, _) = await vm.crearToroInseminacion(
      codigoPajuela: 'BR-700-IA',
      nombreToro: 'Sultán IA',
      raza: 'Brahman',
    );

    final fechaSalto250 = DateTime.now()
        .subtract(const Duration(days: 250))
        .toIso8601String()
        .substring(0, 10);

    await vm.registrarAnimalCenso(
      numeroIdentificador: '801',
      hierro: 'HR4',
      nombreAlias: 'Estrella',
      sexo: 'Hembra',
      fechaNacimiento: '2021-04-15',
      raza: vm.razas.first,
      lote: lote,
      proposito: 'Leche',
      condicionFisiologica: 'Vaca escotera',
      estaPrenada: true,
      fechaUltimoServicio: fechaSalto250,
      tipoServicioActual: 'Inseminación Artificial',
      toroInseminacion: toroIa,
      pesoActualKg: 480,
    );

    final (becerra, _) = await vm.registrarAnimalCenso(
      numeroIdentificador: '802',
      hierro: 'HR4',
      nombreAlias: '',
      sexo: 'Hembra',
      raza: vm.razas.first,
      proposito: 'Doble Propósito',
      condicionFisiologica: 'Becerra',
      estaPrenada: false,
      pesoActualKg: 140,
    );

    // Promoción automática por peso: Becerra (140) -> 210 kg (Mauta) -> 305 kg (Novilla)
    final hoyIso = DateTime.now().toIso8601String().substring(0, 10);
    await vm.registrarPesajeManga(
      animal: becerra,
      nuevoPesoKg: 210,
      fechaPesajeIso: hoyIso,
    );
    expect(
      vm.repo.obtenerAnimalPorNumeroO1('802')?.condicionFisiologica,
      'Mauta',
    );
    await vm.registrarPesajeManga(
      animal: vm.repo.obtenerAnimalPorNumeroO1('802')!,
      nuevoPesoKg: 305,
      fechaPesajeIso: hoyIso,
    );
    expect(
      vm.repo.obtenerAnimalPorNumeroO1('802')?.condicionFisiologica,
      'Novilla',
    );

    // Renderizar Censo en 360x800 y verificar categorías, orden numérico, etiquetaDisplay (sin "Ejemplar") y sin Lotes
    vm.navegarA(ModuloActivo.ganadoCenso);
    await tester.pumpWidget(FincaControlApp(vm: vm));
    await tester.pumpAndSettle();
    expect(find.textContaining('Vaca escotera (1)'), findsOneWidget);
    expect(find.textContaining('Novilla (1)'), findsOneWidget);
    expect(find.textContaining('Toro (0)'), findsOneWidget);
    expect(find.textContaining('Filtrar por Lote'), findsNothing);
    expect(find.textContaining('N°: Menor → Mayor'), findsOneWidget);
    expect(find.text('Novilla #802'), findsOneWidget);
    expect(find.textContaining('Ejemplar #802'), findsNothing);
    expect(tester.takeException(), isNull);

    // Abrir Hoja de Vida de #801 y desplegar su trazabilidad de Reproducción
    await tester.ensureVisible(find.text('Estrella'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Estrella'));
    await tester.pumpAndSettle();
    expect(find.text('2021-04-15'), findsOneWidget);
    expect(find.textContaining('Por parir'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Reproducción: 1'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Reproducción: 1'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('Preñada registrada al alta'),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.textContaining('Preñada registrada al alta'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Cerrar Hoja de Vida y verificar Reproducción (sin botones sueltos de vacas + Control >240d y Toros de Inseminación)
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    vm.navegarA(ModuloActivo.reproduccionPartos);
    await tester.pumpAndSettle();
    expect(find.text('Estrella'), findsNothing); // No muestra botones sueltos hasta tocar buscador
    await tester.tap(find.textContaining('Control (1)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Por parir >240d (1)'), findsOneWidget);
    expect(find.textContaining('Toros de Inseminación (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Registrar fallecimiento de #802 y verificar que sale del censo activo y pasa a historialMuertes
    await vm.registrarFallecimientoAnimal(
      animal: vm.repo.obtenerAnimalPorNumeroO1('802')!,
      fechaFallecimientoIso: hoyIso,
      causa: 'Accidente / Trauma',
    );
    expect(vm.repo.obtenerAnimalPorNumeroO1('802'), isNull);
    expect(vm.historialMuertes.length, 1);
    expect(vm.historialMuertes.first.etiquetaDisplay, 'Novilla #802');
  });
}
