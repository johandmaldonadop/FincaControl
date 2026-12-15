import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

class OnboardingSetupScreen extends StatefulWidget {
  final AppViewModel vm;
  const OnboardingSetupScreen({super.key, required this.vm});

  @override
  State<OnboardingSetupScreen> createState() => _OnboardingSetupScreenState();
}

class _OnboardingSetupScreenState extends State<OnboardingSetupScreen> {
  // Paso 0 siempre pregunta PRIMERO: 'NUBE' vs 'SOLO_LOCAL'
  // Si 'SOLO_LOCAL': Paso 0 (Modo) -> Paso 1 (Datos de Finca y entrar sin cuenta)
  // Si 'NUBE':       Paso 0 (Modo) -> Paso 1 (Cuenta verificada) -> Paso 2 (Datos de Finca y guardar en Nube)
  int _pasoActual = 0;
  String _modoElegido = 'NUBE'; // 'NUBE' | 'SOLO_LOCAL'

  // Cuenta Principal del Administrador (solo cuando _modoElegido == 'NUBE')
  final _nombreUsuarioCtrl = TextEditingController();
  final _cedulaCtrl = TextEditingController();
  final _cargoCtrl = TextEditingController(text: 'Propietario / Administrador');
  final _loginCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _passConfirmCtrl = TextEditingController();
  bool _ocultarPass = true;

  // Estado de verificación en vivo del @usuario en la nube
  bool _verificandoLogin = false;
  bool? _loginDisponible;
  String? _mensajeDisponibilidad;
  String _ultimoLoginVerificado = '';

  // Datos Básicos de la Finca
  final _nombreFincaCtrl = TextEditingController();
  final _hierroCtrl = TextEditingController();
  final _ubicacionCtrl = TextEditingController();
  final _tanqueCtrl = TextEditingController(text: '2000');
  final _precioLecheCtrl = TextEditingController(text: '0.45');
  final _precioCarneCtrl = TextEditingController(text: '1.85');
  String _proposito = 'Doble Propósito';

  String? _errorLocalPaso;

  @override
  void dispose() {
    _nombreUsuarioCtrl.dispose();
    _cedulaCtrl.dispose();
    _cargoCtrl.dispose();
    _loginCtrl.dispose();
    _passCtrl.dispose();
    _passConfirmCtrl.dispose();
    _nombreFincaCtrl.dispose();
    _hierroCtrl.dispose();
    _ubicacionCtrl.dispose();
    _tanqueCtrl.dispose();
    _precioLecheCtrl.dispose();
    _precioCarneCtrl.dispose();
    super.dispose();
  }

  int get _totalPasos => _modoElegido == 'NUBE' ? 3 : 2;

  String get _tituloPasoActual {
    if (_pasoActual == 0) {
      return '1. Elige dónde guardar tus datos';
    }
    if (_modoElegido == 'SOLO_LOCAL') {
      return '2. Datos Básicos de la Finca (Modo Local)';
    }
    if (_pasoActual == 1) {
      return '2. Crea tu Cuenta Única en la Nube';
    }
    return '3. Datos Básicos de tu Finca';
  }

  void _continuarDesdeModo() {
    widget.vm.limpiarError();
    setState(() {
      _errorLocalPaso = null;
      _pasoActual = 1;
    });
  }

  Future<bool> _comprobarDisponibilidadLogin() async {
    final login = _loginCtrl.text.trim().toLowerCase().replaceAll(' ', '');
    if (login.length < 3) {
      setState(() {
        _loginDisponible = false;
        _mensajeDisponibilidad =
            'El usuario debe tener al menos 3 caracteres sin espacios.';
      });
      return false;
    }

    setState(() {
      _verificandoLogin = true;
      _errorLocalPaso = null;
    });
    final (disp, msg) =
        await widget.vm.verificarDisponibilidadUsuarioNube(login);
    if (!mounted) return false;
    setState(() {
      _verificandoLogin = false;
      _loginDisponible = disp;
      _mensajeDisponibilidad = msg;
      _ultimoLoginVerificado = disp ? login : '';
    });
    return disp;
  }

  Future<void> _avanzarDesdeCuentaNube() async {
    final nombre = _nombreUsuarioCtrl.text.trim();
    final login = _loginCtrl.text.trim().toLowerCase().replaceAll(' ', '');
    final pass = _passCtrl.text.trim();
    final confirm = _passConfirmCtrl.text.trim();

    if (nombre.isEmpty || login.isEmpty || pass.isEmpty) {
      setState(() {
        _errorLocalPaso =
            'Completa tu nombre completo, usuario único y contraseña.';
      });
      return;
    }
    if (login.length < 3) {
      setState(() {
        _errorLocalPaso =
            'El nombre de usuario debe tener al menos 3 caracteres.';
      });
      return;
    }
    if (pass.length < 4) {
      setState(() {
        _errorLocalPaso =
            'La contraseña o PIN debe tener al menos 4 caracteres.';
      });
      return;
    }
    if (pass != confirm) {
      setState(() {
        _errorLocalPaso = 'Las contraseñas no coinciden. Verifícalas.';
      });
      return;
    }

    // Siempre verificar en línea que nadie más tenga ese @usuario (ni dueños ni trabajadores de ninguna finca)
    if (_loginDisponible != true || _ultimoLoginVerificado != login) {
      final ok = await _comprobarDisponibilidadLogin();
      if (!ok) {
        setState(() {
          _errorLocalPaso = _mensajeDisponibilidad ??
              'Ese nombre de usuario no está disponible.';
        });
        return;
      }
    }

    widget.vm.limpiarError();
    setState(() {
      _errorLocalPaso = null;
      _pasoActual = 2;
    });
  }

  bool _validarCamposFinca() {
    final finca = _nombreFincaCtrl.text.trim();
    final hierro = _hierroCtrl.text.trim();
    final tanque = double.tryParse(_tanqueCtrl.text.trim()) ?? 0;

    if (finca.isEmpty || hierro.isEmpty) {
      setState(() {
        _errorLocalPaso =
            'Indica el nombre de tu finca y el hierro o marca oficial.';
      });
      return false;
    }
    if (tanque <= 0) {
      setState(() {
        _errorLocalPaso =
            'Ingresa una capacidad válida para el tanque de leche (mayor a 0 L).';
      });
      return false;
    }
    return true;
  }

  ConfiguracionFinca _construirConfiguracion() {
    return ConfiguracionFinca(
      nombreFinca: _nombreFincaCtrl.text.trim(),
      hierroOficial: _hierroCtrl.text.trim(),
      propositoPrincipal: _proposito,
      ubicacion: _ubicacionCtrl.text.trim(),
      capacidadTanqueLitros:
          double.tryParse(_tanqueCtrl.text.trim()) ?? 2000.0,
      precioRefLeche: double.tryParse(_precioLecheCtrl.text.trim()) ?? 0.45,
      precioRefCarneKg: double.tryParse(_precioCarneCtrl.text.trim()) ?? 1.85,
    );
  }

  Future<void> _finalizarRegistroFinca() async {
    if (!_validarCamposFinca()) return;
    setState(() => _errorLocalPaso = null);
    final cfg = _construirConfiguracion();

    if (_modoElegido == 'SOLO_LOCAL') {
      await widget.vm.finalizarOnboardingSoloLocal(datosFinca: cfg);
    } else {
      await widget.vm.finalizarOnboardingConectadoNube(
        nombreCompleto: _nombreUsuarioCtrl.text.trim(),
        cedulaTelefono: _cedulaCtrl.text.trim(),
        cargoFinca: _cargoCtrl.text.trim(),
        identificadorAcceso: _loginCtrl.text.trim(),
        credencial: _passCtrl.text.trim(),
        datosFinca: cfg,
      );
    }
  }

  void _abrirDialogoVincularFincaExistente() {
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    bool ocultar = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModal) {
            final vm = widget.vm;
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.viewInsetsOf(ctx).bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '🔑 Iniciar Sesión en Finca Registrada',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AgroColors.textMain,
                    ),
                  ),
                  const Text(
                    'Si ya creaste tu cuenta en la nube o eres trabajador con usuario asignado, ingresa tus credenciales para descargar tu finca en este teléfono:',
                    style: TextStyle(fontSize: 13.5, color: AgroColors.textMuted),
                  ),
                  if (vm.mensajeError != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AgroColors.dangerBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AgroColors.dangerBorder),
                      ),
                      child: Text(
                        '⚠️ ${vm.mensajeError}',
                        style: const TextStyle(
                          color: AgroColors.dangerText,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: userCtrl,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Usuario *',
                      prefixIcon: Icon(Icons.alternate_email),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passCtrl,
                    obscureText: ocultar,
                    decoration: InputDecoration(
                      labelText: 'Contraseña / PIN *',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        onPressed: () => setModal(() => ocultar = !ocultar),
                        icon: Icon(
                          ocultar
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: vm.cargando
                        ? null
                        : () async {
                            final ok = await vm.vincularFincaExistente(
                              identificador: userCtrl.text,
                              credencial: passCtrl.text,
                            );
                            if (ok && ctx.mounted) {
                              Navigator.pop(ctx);
                            } else {
                              setModal(() {});
                            }
                          },
                    child: Text(
                      vm.cargando
                          ? 'Conectando...'
                          : 'Iniciar Sesión y Descargar Finca',
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final mensajeAlerta = _errorLocalPaso ?? vm.mensajeError;
    final total = _totalPasos;
    final pasoMostrado = (_pasoActual + 1).clamp(1, total);

    return Scaffold(
      backgroundColor: AgroColors.bgApp,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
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
                    // Cabecera con Progreso Dinámico (2 pasos en Local, 3 pasos en Nube)
                    Container(
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [AgroColors.primaryDark, AgroColors.primary],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(26),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'CONFIGURACIÓN INICIAL • PASO $pasoMostrado DE $total',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            '🐄 Bienvenido a FincaControl',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _tituloPasoActual,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.92),
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: List.generate(total, (index) {
                              final completado = index <= _pasoActual;
                              return Expanded(
                                child: Container(
                                  height: 6,
                                  margin: EdgeInsets.only(
                                    right: index < total - 1 ? 6 : 0,
                                  ),
                                  decoration: BoxDecoration(
                                    color: completado
                                        ? Colors.white
                                        : Colors.white.withValues(alpha: 0.28),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (mensajeAlerta != null) ...[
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
                                '⚠️ $mensajeAlerta',
                                style: const TextStyle(
                                  color: AgroColors.dangerText,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],

                          if (_pasoActual == 0) _construirPasoSeleccionModo(vm),
                          if (_pasoActual == 1 && _modoElegido == 'NUBE')
                            _construirPasoCuentaNube(),
                          if ((_pasoActual == 1 &&
                                  _modoElegido == 'SOLO_LOCAL') ||
                              (_pasoActual == 2 && _modoElegido == 'NUBE'))
                            _construirPasoFinca(vm),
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

  Widget _construirPasoSeleccionModo(AppViewModel vm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '¿Cómo deseas comenzar a usar la aplicación?',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: AgroColors.textMain,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Elige si deseas respaldar tu finca en la nube con una cuenta verificada o usarla directamente en este teléfono sin crear cuenta.',
          style: TextStyle(fontSize: 13.8, color: AgroColors.textMuted),
        ),
        const SizedBox(height: 16),

        _TarjetaModoConexion(
          seleccionada: _modoElegido == 'NUBE',
          icono: '☁️',
          titulo: 'Guardar en la Nube (Con Cuenta)',
          descripcion:
              'Crea tu usuario único verificado, respalda tu finca en internet y permite conectar teléfonos de trabajadores (con trabajo offline en campo).',
          etiquetaRecomendada: 'Requiere Internet para verificar usuario',
          onTap: () => setState(() {
            _modoElegido = 'NUBE';
            _errorLocalPaso = null;
            widget.vm.limpiarError();
          }),
        ),
        const SizedBox(height: 12),
        _TarjetaModoConexion(
          seleccionada: _modoElegido == 'SOLO_LOCAL',
          icono: '📱',
          titulo: 'Usar en Modo Local (Sin Cuenta)',
          descripcion:
              'No necesitas usuario ni contraseña. Ingresa solo los datos de tu finca y úsala 100% en este teléfono. Si luego deseas usar la nube, podrás crear tu cuenta cuando tengas internet.',
          etiquetaRecomendada: 'Sin cuenta • Sin Internet',
          onTap: () => setState(() {
            _modoElegido = 'SOLO_LOCAL';
            _errorLocalPaso = null;
            widget.vm.limpiarError();
          }),
        ),

        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: _continuarDesdeModo,
          child: Text(
            _modoElegido == 'NUBE'
                ? 'Continuar: Crear Cuenta en la Nube ➔'
                : 'Continuar: Configurar Finca en Local ➔',
          ),
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: _abrirDialogoVincularFincaExistente,
          icon: const Icon(Icons.vpn_key_outlined, size: 18),
          label: const Text(
            '¿Ya tienes una cuenta en la nube? Iniciar Sesión aquí',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _construirPasoCuentaNube() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Crea la cuenta administradora de esta finca. Los nombres de usuario son únicos en todo FincaControl y nunca sobrescriben cuentas existentes.',
          style: TextStyle(fontSize: 13.8, color: AgroColors.textMuted),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _nombreUsuarioCtrl,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Tu Nombre Completo *',
            prefixIcon: Icon(Icons.badge_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _cedulaCtrl,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Cédula o Teléfono (Opcional)',
            prefixIcon: Icon(Icons.phone_android_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _cargoCtrl,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Cargo en la Finca *',
            prefixIcon: Icon(Icons.work_outline),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _loginCtrl,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_loginDisponible != null || _mensajeDisponibilidad != null) {
              setState(() {
                _loginDisponible = null;
                _mensajeDisponibilidad = null;
              });
            }
          },
          decoration: InputDecoration(
            labelText: 'Usuario Único de Acceso *',
            helperText: 'Sin espacios (ej. jose_hato1)',
            prefixIcon: const Icon(Icons.alternate_email),
            suffixIcon: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed:
                    _verificandoLogin ? null : _comprobarDisponibilidadLogin,
                child: _verificandoLogin
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        'Verificar',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
              ),
            ),
          ),
        ),
        if (_mensajeDisponibilidad != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _loginDisponible == true
                  ? AgroColors.successBg
                  : AgroColors.dangerBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _loginDisponible == true
                    ? AgroColors.primaryBorder
                    : AgroColors.dangerBorder,
              ),
            ),
            child: Text(
              _loginDisponible == true
                  ? '✅ $_mensajeDisponibilidad'
                  : '🚫 $_mensajeDisponibilidad',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _loginDisponible == true
                    ? AgroColors.successText
                    : AgroColors.dangerText,
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _passCtrl,
          obscureText: _ocultarPass,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Crea tu Contraseña o PIN *',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              onPressed: () => setState(() => _ocultarPass = !_ocultarPass),
              icon: Icon(
                _ocultarPass
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _passConfirmCtrl,
          obscureText: _ocultarPass,
          onSubmitted: (_) => _avanzarDesdeCuentaNube(),
          decoration: const InputDecoration(
            labelText: 'Confirmar Contraseña o PIN *',
            prefixIcon: Icon(Icons.verified_user_outlined),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _verificandoLogin
                    ? null
                    : () => setState(() {
                          _errorLocalPaso = null;
                          _pasoActual = 0;
                        }),
                child: const Text('← Atrás'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed:
                    _verificandoLogin ? null : _avanzarDesdeCuentaNube,
                child: Text(
                  _verificandoLogin
                      ? 'Verificando usuario...'
                      : 'Siguiente: Datos de Finca ➔',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _construirPasoFinca(AppViewModel vm) {
    final esLocal = _modoElegido == 'SOLO_LOCAL';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          esLocal
              ? 'Ingresa los datos de tu finca para comenzar de inmediato sin cuenta. Si más adelante decides respaldar en la nube, podrás crear una cuenta desde la app.'
              : 'Registra los datos de tu nueva unidad de producción. Se creará como una finca independiente asociada a @${_loginCtrl.text.trim().toLowerCase()}.',
          style: const TextStyle(fontSize: 13.8, color: AgroColors.textMuted),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _nombreFincaCtrl,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Nombre de la Finca / Hato *',
            prefixIcon: Icon(Icons.agriculture_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _hierroCtrl,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Hierro Oficial / Iniciales *',
            helperText: 'Marca de propiedad predeterminada para tus animales',
            prefixIcon: Icon(Icons.tag),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _proposito,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Propósito Productivo Principal *',
          ),
          items: const [
            DropdownMenuItem(
              value: 'Doble Propósito',
              child: Text('Doble Propósito (Leche y Carne)'),
            ),
            DropdownMenuItem(
              value: 'Leche',
              child: Text('Lechería Especializada'),
            ),
            DropdownMenuItem(
              value: 'Carne',
              child: Text('Cría y Ceba (Carne)'),
            ),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _proposito = v);
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _ubicacionCtrl,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Ubicación / Municipio (Opcional)',
            prefixIcon: Icon(Icons.location_on_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _tanqueCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Capacidad del Tanque de Leche (L) *',
            prefixIcon: Icon(Icons.water_drop_outlined),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _precioLecheCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Ref. Leche (\$/L)',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _precioCarneCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Ref. Carne (\$/Kg)',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: vm.cargando ? null : _finalizarRegistroFinca,
          child: vm.cargando
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : Text(
                  esLocal
                      ? '📱 Guardar Finca en Local y Empezar'
                      : '☁️ Crear Cuenta y Guardar Finca en la Nube',
                ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: vm.cargando
              ? null
              : () => setState(() {
                    _errorLocalPaso = null;
                    _pasoActual = esLocal ? 0 : 1;
                  }),
          child: const Text('← Atrás'),
        ),
      ],
    );
  }
}

class _TarjetaModoConexion extends StatelessWidget {
  final bool seleccionada;
  final String icono;
  final String titulo;
  final String descripcion;
  final String etiquetaRecomendada;
  final VoidCallback onTap;

  const _TarjetaModoConexion({
    required this.seleccionada,
    required this.icono,
    required this.titulo,
    required this.descripcion,
    required this.etiquetaRecomendada,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: seleccionada ? AgroColors.successBg : AgroColors.bgApp,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: seleccionada
                  ? AgroColors.primary
                  : AgroColors.borderMedium,
              width: seleccionada ? 2.2 : 1.4,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(icono, style: const TextStyle(fontSize: 28)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: seleccionada
                                  ? AgroColors.primary
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              etiquetaRecomendada,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: seleccionada
                                    ? Colors.white
                                    : AgroColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      titulo,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      descripcion,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AgroColors.textMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                seleccionada
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: seleccionada ? AgroColors.primary : AgroColors.textDim,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
