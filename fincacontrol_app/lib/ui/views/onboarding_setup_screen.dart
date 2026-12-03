import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';
import 'server_config_sheet.dart';

class OnboardingSetupScreen extends StatefulWidget {
  final AppViewModel vm;
  const OnboardingSetupScreen({super.key, required this.vm});

  @override
  State<OnboardingSetupScreen> createState() => _OnboardingSetupScreenState();
}

class _OnboardingSetupScreenState extends State<OnboardingSetupScreen> {
  int _pasoActual = 0; // 0: Usuario Principal, 1: Datos de Finca, 2: Modo Nube vs Local

  // Paso 1: Cuenta Principal del Administrador
  final _nombreUsuarioCtrl = TextEditingController();
  final _cedulaCtrl = TextEditingController();
  final _cargoCtrl = TextEditingController(text: 'Propietario / Administrador');
  final _loginCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _passConfirmCtrl = TextEditingController();
  bool _ocultarPass = true;

  // Paso 2: Datos Básicos de la Finca
  final _nombreFincaCtrl = TextEditingController();
  final _hierroCtrl = TextEditingController();
  final _ubicacionCtrl = TextEditingController();
  final _tanqueCtrl = TextEditingController(text: '2000');
  final _precioLecheCtrl = TextEditingController(text: '0.45');
  final _precioCarneCtrl = TextEditingController(text: '1.85');
  String _proposito = 'Doble Propósito';

  // Paso 3: Selección de Modo Inicial ('LOCAL' o 'NUBE')
  String _modoElegido = 'LOCAL';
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

  void _avanzarPaso1() {
    final nombre = _nombreUsuarioCtrl.text.trim();
    final login = _loginCtrl.text.trim().replaceAll(' ', '');
    final pass = _passCtrl.text.trim();
    final confirm = _passConfirmCtrl.text.trim();

    if (nombre.isEmpty || login.isEmpty || pass.isEmpty) {
      setState(() {
        _errorLocalPaso =
            'Completa tu nombre completo, usuario de acceso y contraseña.';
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

    widget.vm.limpiarError();
    setState(() {
      _errorLocalPaso = null;
      _pasoActual = 1;
    });
  }

  void _avanzarPaso2() {
    final finca = _nombreFincaCtrl.text.trim();
    final hierro = _hierroCtrl.text.trim();
    final tanque = double.tryParse(_tanqueCtrl.text.trim()) ?? 0;

    if (finca.isEmpty || hierro.isEmpty) {
      setState(() {
        _errorLocalPaso =
            'Indica el nombre de tu finca y el hierro o marca oficial.';
      });
      return;
    }
    if (tanque <= 0) {
      setState(() {
        _errorLocalPaso =
            'Ingresa una capacidad válida para el tanque de leche (mayor a 0 L).';
      });
      return;
    }

    widget.vm.limpiarError();
    setState(() {
      _errorLocalPaso = null;
      _pasoActual = 2;
    });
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

  Future<void> _finalizarConfiguracion() async {
    setState(() => _errorLocalPaso = null);
    final cfg = _construirConfiguracion();

    if (_modoElegido == 'NUBE') {
      await widget.vm.finalizarOnboardingConectadoNube(
        nombreCompleto: _nombreUsuarioCtrl.text.trim(),
        cedulaTelefono: _cedulaCtrl.text.trim(),
        cargoFinca: _cargoCtrl.text.trim(),
        identificadorAcceso: _loginCtrl.text.trim(),
        credencial: _passCtrl.text.trim(),
        datosFinca: cfg,
      );
    } else {
      await widget.vm.finalizarOnboardingEnModoLocal(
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          '🔗 Conectar a Finca ya Registrada',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.textMain,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Configurar servidor',
                        onPressed: () => mostrarHojaConexionServidor(ctx, vm),
                        icon: const Icon(Icons.settings_outlined),
                      ),
                    ],
                  ),
                  const Text(
                    'Si ya registraste tu finca antes en la nube o eres trabajador con cuenta asignada, inicia sesión para descargar los datos en este teléfono:',
                    style: TextStyle(fontSize: 13.5, color: AgroColors.textMuted),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: userCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Usuario *',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passCtrl,
                    obscureText: ocultar,
                    decoration: InputDecoration(
                      labelText: 'Contraseña / PIN *',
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
                          : 'Vincular Teléfono e Ingresar',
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
    final titulosPaso = [
      '1. Crea tu Cuenta Principal',
      '2. Datos Básicos de la Finca',
      '3. Respaldo y Conectividad',
    ];

    final mensajeAlerta = _errorLocalPaso ?? vm.mensajeError;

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
                    // Cabecera de Bienvenida con Progreso de 3 Pasos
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
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    'CONFIGURACIÓN INICIAL • PASO ${_pasoActual + 1} DE 3',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Ajustes de servidor',
                                onPressed: () =>
                                    mostrarHojaConexionServidor(context, vm),
                                icon: const Icon(
                                  Icons.settings_outlined,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ],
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
                            titulosPaso[_pasoActual],
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.92),
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 14),
                          // Barra visual de progreso de 3 segmentos
                          Row(
                            children: List.generate(3, (index) {
                              final completado = index <= _pasoActual;
                              return Expanded(
                                child: Container(
                                  height: 6,
                                  margin: EdgeInsets.only(
                                    right: index < 2 ? 6 : 0,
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

                          if (_pasoActual == 0) _construirPasoUsuario(),
                          if (_pasoActual == 1) _construirPasoFinca(),
                          if (_pasoActual == 2) _construirPasoConectividad(vm),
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

  Widget _construirPasoUsuario() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Configura la cuenta administradora principal de tu finca. Con este usuario y contraseña entrarás a gestionar tu rebaño y tu equipo.',
          style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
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
          decoration: const InputDecoration(
            labelText: 'Crea tu Usuario de Acceso *',
            helperText: 'Sin espacios (lo usarás para iniciar sesión)',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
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
          onSubmitted: (_) => _avanzarPaso1(),
          decoration: const InputDecoration(
            labelText: 'Confirmar Contraseña o PIN *',
            prefixIcon: Icon(Icons.verified_user_outlined),
          ),
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: _avanzarPaso1,
          child: const Text('Siguiente: Datos de la Finca ➔'),
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: _abrirDialogoVincularFincaExistente,
          icon: const Icon(Icons.cloud_download_outlined, size: 18),
          label: const Text(
            '¿Tu finca ya está registrada en la nube? Vincular aquí',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _construirPasoFinca() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Registra la información base de tu unidad de producción. Podrás modificarla más adelante en Configuración.',
          style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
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
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() {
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
                onPressed: _avanzarPaso2,
                child: const Text('Siguiente ➔'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _construirPasoConectividad(AppViewModel vm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '¿Cómo deseas iniciar el almacenamiento de tus datos?',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: AgroColors.textMain,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Sabemos que en la finca no siempre hay cobertura. Elige cómo empezar ahora; aunque trabajes en local, cuando tu teléfono tenga conexión enviará todo automáticamente a la base de datos.',
          style: TextStyle(fontSize: 13.8, color: AgroColors.textMuted),
        ),
        const SizedBox(height: 16),

        _TarjetaModoConexion(
          seleccionada: _modoElegido == 'LOCAL',
          icono: '📱',
          titulo: 'Guardar en Local (Sin depender de Internet)',
          descripcion:
              'Guarda todo directamente en el teléfono para empezar a usar la app de inmediato en el campo. Cuando haya señal de internet, sincronizará automáticamente con la base de datos.',
          etiquetaRecomendada: 'Ideal en Finca / Sin Señal',
          onTap: () => setState(() {
            _modoElegido = 'LOCAL';
            widget.vm.limpiarError();
          }),
        ),
        const SizedBox(height: 12),
        _TarjetaModoConexion(
          seleccionada: _modoElegido == 'NUBE',
          icono: '☁️',
          titulo: 'Conectarse a Internet ahora (Base de Datos)',
          descripcion:
              'Registra tu finca y tu usuario de inmediato en la base de datos central en línea para tener respaldo inmediato en la nube.',
          etiquetaRecomendada: 'Requiere Internet activo',
          onTap: () => setState(() {
            _modoElegido = 'NUBE';
            widget.vm.limpiarError();
          }),
        ),

        if (_modoElegido == 'NUBE') ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => mostrarHojaConexionServidor(context, vm),
              icon: const Icon(Icons.settings_ethernet, size: 16),
              label: Text(
                'Servidor: ${vm.urlServidor}',
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ),
        ],

        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: vm.cargando ? null : _finalizarConfiguracion,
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
                  _modoElegido == 'LOCAL'
                      ? '📱 Guardar en Local y Empezar'
                      : '☁️ Conectar y Guardar en Base de Datos',
                ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: vm.cargando
              ? null
              : () => setState(() {
                    _errorLocalPaso = null;
                    _pasoActual = 1;
                  }),
          child: const Text('← Revisar Datos de la Finca'),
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
                        Container(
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
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: seleccionada
                                  ? Colors.white
                                  : AgroColors.textMuted,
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
