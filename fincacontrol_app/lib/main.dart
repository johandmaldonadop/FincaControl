import 'package:material_ui/material_ui.dart';

import 'data/repositories/finca_repository.dart';
import 'data/services/api_service.dart';
import 'data/services/local_sqlite_service.dart';
import 'ui/core/agro_theme.dart';
import 'ui/view_models/app_view_model.dart';
import 'ui/views/app_shell_screen.dart';
import 'ui/views/login_screen.dart';
import 'ui/views/onboarding_setup_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FincaRepository(
    api: ApiService(),
    localDb: LocalSqliteService(),
  );
  final viewModel = AppViewModel(repo: repo)..inicializar();
  runApp(FincaControlApp(vm: viewModel));
}

class FincaControlApp extends StatefulWidget {
  final AppViewModel vm;
  const FincaControlApp({super.key, required this.vm});

  @override
  State<FincaControlApp> createState() => _FincaControlAppState();
}

class _FincaControlAppState extends State<FincaControlApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.vm.onAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    return MaterialApp(
      title: 'FincaControl',
      debugShowCheckedModeBanner: false,
      theme: AgroTheme.build(),
      home: ListenableBuilder(
        listenable: vm,
        builder: (context, _) {
          if (vm.inicializando) {
            return const Scaffold(
              body: Center(
                child: CircularProgressIndicator(color: AgroColors.primary),
              ),
            );
          }
          if (vm.requiereConfiguracionInicial) {
            return OnboardingSetupScreen(vm: vm);
          }
          if (!vm.sesionAutenticada) {
            return LoginScreen(vm: vm);
          }
          return AppShellScreen(vm: vm);
        },
      ),
    );
  }
}
