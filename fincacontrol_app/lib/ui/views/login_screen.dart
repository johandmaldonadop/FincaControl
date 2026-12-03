import 'package:material_ui/material_ui.dart';

import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';
import 'server_config_sheet.dart';

class LoginScreen extends StatefulWidget {
  final AppViewModel vm;
  const LoginScreen({super.key, required this.vm});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _ocultarPass = true;

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _ejecutarLogin() async {
    await widget.vm.login(_userCtrl.text, _passCtrl.text);
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    return Scaffold(
      backgroundColor: AgroColors.bgApp,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(26),
                  border:
                      Border.all(color: AgroColors.borderSubtle, width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x140F172A),
                      blurRadius: 24,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Cabecera Esmeralda Limpia con ícono discreto de conexión
                    Container(
                      padding: const EdgeInsets.fromLTRB(22, 16, 14, 26),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [AgroColors.primaryDark, AgroColors.primary],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                      ),
                      child: Column(
                        children: [
                          Align(
                            alignment: Alignment.topRight,
                            child: IconButton(
                              tooltip: 'Configuración de sincronización',
                              onPressed: () =>
                                  mostrarHojaConexionServidor(context, vm),
                              icon: const Icon(
                                Icons.settings_outlined,
                                color: Colors.white70,
                                size: 20,
                              ),
                            ),
                          ),
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              '🐄',
                              style: TextStyle(fontSize: 34),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Iniciar Sesión',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            vm.configuracion.nombreFinca,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.92),
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (vm.mensajeError != null) ...[
                            Container(
                              padding: const EdgeInsets.all(13),
                              margin: const EdgeInsets.only(bottom: 16),
                              decoration: BoxDecoration(
                                color: AgroColors.dangerBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AgroColors.dangerBorder,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                '🚫 ${vm.mensajeError}',
                                style: const TextStyle(
                                  color: AgroColors.dangerText,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],

                          const Text(
                            'Usuario',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AgroColors.textMain,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _userCtrl,
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => vm.limpiarError(),
                            decoration: const InputDecoration(
                              hintText: 'Ingresa tu usuario asignado',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Contraseña o PIN',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AgroColors.textMain,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _passCtrl,
                            obscureText: _ocultarPass,
                            onChanged: (_) => vm.limpiarError(),
                            onSubmitted: (_) => _ejecutarLogin(),
                            decoration: InputDecoration(
                              hintText: 'Ingresa tu contraseña o PIN',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                tooltip: _ocultarPass ? 'Mostrar' : 'Ocultar',
                                onPressed: () => setState(
                                  () => _ocultarPass = !_ocultarPass,
                                ),
                                icon: Icon(
                                  _ocultarPass
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          ElevatedButton(
                            onPressed: vm.cargando ? null : _ejecutarLogin,
                            child: vm.cargando
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Ingresar'),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AgroColors.bgApp,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.offline_bolt_outlined,
                                  size: 18,
                                  color: AgroColors.primary,
                                ),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Acceso disponible con o sin señal de internet en la finca.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AgroColors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
