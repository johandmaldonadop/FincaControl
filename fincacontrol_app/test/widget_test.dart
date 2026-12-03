import 'package:fincacontrol_app/data/repositories/finca_repository.dart';
import 'package:fincacontrol_app/data/services/api_service.dart';
import 'package:fincacontrol_app/data/services/local_sqlite_service.dart';
import 'package:fincacontrol_app/domain/models/app_models.dart';
import 'package:fincacontrol_app/main.dart';
import 'package:fincacontrol_app/ui/view_models/app_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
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
    // Verifica que NO aparezcan perfiles de demostración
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

    // 1. Ya no pide onboarding y encoló BOOTSTRAP_INICIAL para subir cuando haya internet
    expect(vm.requiereConfiguracionInicial, isFalse);
    expect(vm.sesionAutenticada, isTrue);
    expect(vm.colaPendienteCount, 1);
    expect(vm.colaPendiente.first.tipoOperacion, 'BOOTSTRAP_INICIAL');

    // 2. Al cerrar sesión muestra el Login limpio (nunca vuelve a mostrar el onboarding)
    await vm.cerrarSesion();
    await tester.pumpWidget(FincaControlApp(vm: vm));
    expect(find.text('Iniciar Sesión'), findsOneWidget);
    expect(find.text('Agropecuaria El Samán'), findsOneWidget);
    expect(find.textContaining('admin'), findsNothing);
    expect(find.textContaining('cperez'), findsNothing);

    // 3. Inicia sesión completamente SIN internet usando las credenciales locales
    final okOffline = await vm.login('jchacon', 'claveSegura26');
    expect(okOffline, isTrue);
    expect(vm.sesionAutenticada, isTrue);
    expect(vm.usuarioActual?.nombreCompleto, 'José Chacón');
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
}
