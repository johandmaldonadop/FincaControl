import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';
import 'activar_nube_sheet.dart';

class UsuariosScreen extends StatefulWidget {
  final AppViewModel vm;
  const UsuariosScreen({super.key, required this.vm});

  @override
  State<UsuariosScreen> createState() => _UsuariosScreenState();
}

class _UsuariosScreenState extends State<UsuariosScreen> {
  final _nombreCtrl = TextEditingController();
  final _cedulaCtrl = TextEditingController();
  final _cargoCtrl = TextEditingController(text: 'Ordeñador (Vaquera)');
  final _cargoFocus = FocusNode();
  final _loginCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  RolUsuario _rolSeleccionado = RolUsuario.operador;
  bool _guardando = false;

  static const List<(String, String)> _cargosSugeridos = [
    ('🥛 Ordeñador', 'Ordeñador (Vaquera)'),
    ('⚖️ Corralero', 'Corralero / Pesador (Manga)'),
    ('🩺 Sanitario / Inseminador', 'Encargado Sanitario / Inseminador'),
    ('🤠 Caporal', 'Caporal de Campo'),
    ('💉 Veterinario', 'Médico Veterinario'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.vm.cargarDirectorioUsuarios();
    });
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _cedulaCtrl.dispose();
    _cargoCtrl.dispose();
    _cargoFocus.dispose();
    _loginCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _crearCuenta() async {
    if (_nombreCtrl.text.trim().isEmpty ||
        _cargoCtrl.text.trim().isEmpty ||
        _loginCtrl.text.trim().isEmpty ||
        _pinCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '⚠️ Completa Nombre, Cargo, Usuario y un PIN de al menos 4 caracteres.',
          ),
        ),
      );
      return;
    }

    setState(() => _guardando = true);
    try {
      final enNube = await widget.vm.crearNuevoUsuario(
        nombreCompleto: _nombreCtrl.text.trim(),
        cedulaTelefono: _cedulaCtrl.text.trim(),
        cargoFinca: _cargoCtrl.text.trim(),
        identificadorAcceso: _loginCtrl.text.trim(),
        pin: _pinCtrl.text.trim(),
        rol: _rolSeleccionado,
      );
      _nombreCtrl.clear();
      _cedulaCtrl.clear();
      _loginCtrl.clear();
      _pinCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enNube
                  ? '✅ Cuenta creada y respaldada en la Base de Datos.'
                  : '📱 Cuenta guardada en el teléfono (lista para iniciar sesión sin internet). Se enviará a la Base de Datos cuando haya conexión.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('🚫 $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _dialogoCambiarPin(UsuarioSistema u) async {
    final ctrl = TextEditingController();
    final nuevo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('🔄 Nuevo PIN para ${u.nombreCorto}'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Nuevo PIN / Contraseña (4+ dígitos)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Guardar PIN'),
          ),
        ],
      ),
    );
    if (nuevo != null && nuevo.length >= 4) {
      try {
        await widget.vm.restablecerPinUsuario(u.idUsuario, nuevo);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('🔑 PIN de ${u.nombreCompleto} actualizado.')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('🚫 $e')));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = widget.vm.directorioUsuarios;
    final activos = lista.where((u) => u.activo).length;
    final operadores =
        lista.where((u) => u.rol == RolUsuario.operador).length;
    final suspendidos = lista.where((u) => !u.activo).length;

    return RefreshIndicator(
      onRefresh: widget.vm.cargarDirectorioUsuarios,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
        children: [
          const Text(
            '👥 Gestión de Usuarios y Roles de Finca',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Crea trabajadores con el cargo que desees y administra su acceso sin perder auditoría histórica.',
            style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
          ),
          const SizedBox(height: 14),

          // Resumen 2x2
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.75,
            children: [
              _MiniStat('👥 Total Cuentas', '${lista.length}'),
              _MiniStat('🟢 Activos', '$activos', color: AgroColors.successText),
              _MiniStat('👷 Trabajadores', '$operadores'),
              _MiniStat(
                '⏸️ Suspendidos',
                '$suspendidos',
                color: AgroColors.dangerText,
              ),
            ],
          ),

          const SizedBox(height: 18),

          if (widget.vm.esModoSoloLocal) ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AgroColors.warningBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AgroColors.warningBorder, width: 1.8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '☁️ Activa primero tu Cuenta Principal en la Nube',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AgroColors.warningText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Actualmente estás usando FincaControl en Modo Local (sin cuenta). Para registrar trabajadores con usuarios únicos verificados y conectar varios teléfonos a tu finca, conéctate a internet y crea tu cuenta principal.',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AgroColors.textMain,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () => mostrarHojaActivarNube(context, widget.vm),
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Crear Cuenta en la Nube Ahora'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ] else
            // Formulario de Alta con Cargo Libre + Sugerencias
            Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AgroColors.primaryBorder, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '➕ Registrar Nuevo Trabajador o Administrador',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AgroColors.textMain,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nombreCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nombre Completo *',
                    hintText: 'Ej: Luis Gómez',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _cedulaCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Cédula / Teléfono',
                    hintText: 'Ej: V-24.110.500',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _cargoCtrl,
                  focusNode: _cargoFocus,
                  decoration: const InputDecoration(
                    labelText: 'Cargo en la Finca * (Escribe el que quieras)',
                    hintText: 'Ej: Quesero, Tractorista, Veterinario...',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ..._cargosSugeridos.map(
                      (item) => ActionChip(
                        label: Text(
                          item.$1,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: () => setState(() => _cargoCtrl.text = item.$2),
                      ),
                    ),
                    ActionChip(
                      backgroundColor: AgroColors.primaryLight,
                      label: const Text(
                        '✏️ Escribir otro...',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AgroColors.primaryDark,
                        ),
                      ),
                      onPressed: () {
                        _cargoCtrl.clear();
                        _cargoFocus.requestFocus();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<RolUsuario>(
                  initialValue: _rolSeleccionado,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Rol de Permisos en la App (RBAC) *',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: RolUsuario.operador,
                      child: Text('👷 Trabajador de Campo (Operador)'),
                    ),
                    DropdownMenuItem(
                      value: RolUsuario.administrador,
                      child: Text('👨‍💼 Administrador General'),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _rolSeleccionado = val);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _loginCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Usuario Login *',
                          hintText: 'Ej: lgomez',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _pinCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Contraseña / PIN *',
                          hintText: 'Mín. 4 caracteres',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _guardando ? null : _crearCuenta,
                  child: Text(
                    _guardando
                        ? 'Guardando...'
                        : '➕ Crear Cuenta y Habilitar Acceso',
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),
          const Text(
            '📋 Directorio de Personal y Control de Acceso',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 10),

          ...lista.map(
            (u) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AgroColors.borderSubtle, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${u.rol == RolUsuario.administrador ? '👨‍💼' : '👷'} ${u.nombreCompleto}',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.textMain,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: u.activo
                              ? AgroColors.successBg
                              : AgroColors.dangerBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          u.activo ? '🟢 Activo' : '🔴 Suspendido',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: u.activo
                                ? AgroColors.successText
                                : AgroColors.dangerText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Cargo: ${u.cargoFinca} • Usuario: @${u.identificadorAcceso}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AgroColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(120, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: () => _dialogoCambiarPin(u),
                        icon: const Icon(Icons.key, size: 16),
                        label: const Text('Cambiar PIN'),
                      ),
                      if (u.idUsuario != widget.vm.usuarioActual?.idUsuario)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(130, 38),
                            foregroundColor: u.activo
                                ? AgroColors.dangerText
                                : AgroColors.successText,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () => widget.vm
                              .cambiarEstadoAccesoUsuario(u.idUsuario, !u.activo),
                          icon: Icon(
                            u.activo ? Icons.pause_circle : Icons.play_circle,
                            size: 16,
                          ),
                          label: Text(u.activo ? 'Suspender' : 'Reactivar'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String val;
  final Color color;
  const _MiniStat(this.label, this.val, {this.color = AgroColors.textMain});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AgroColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AgroColors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            val,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
