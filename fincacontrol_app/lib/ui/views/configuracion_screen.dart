import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

class ConfiguracionScreen extends StatefulWidget {
  final AppViewModel vm;
  const ConfiguracionScreen({super.key, required this.vm});

  @override
  State<ConfiguracionScreen> createState() => _ConfiguracionScreenState();
}

class _ConfiguracionScreenState extends State<ConfiguracionScreen> {
  late TextEditingController _nombreCtrl;
  late TextEditingController _hierroCtrl;
  late TextEditingController _ubicacionCtrl;
  late TextEditingController _tanqueCtrl;
  late TextEditingController _precioLecheCtrl;
  late TextEditingController _precioCarneCtrl;
  String _proposito = 'Doble Propósito';
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final c = widget.vm.configuracion;
    _nombreCtrl = TextEditingController(text: c.nombreFinca);
    _hierroCtrl = TextEditingController(text: c.hierroOficial);
    _ubicacionCtrl = TextEditingController(text: c.ubicacion);
    _tanqueCtrl =
        TextEditingController(text: c.capacidadTanqueLitros.toStringAsFixed(0));
    _precioLecheCtrl =
        TextEditingController(text: c.precioRefLeche.toStringAsFixed(2));
    _precioCarneCtrl =
        TextEditingController(text: c.precioRefCarneKg.toStringAsFixed(2));
    _proposito = c.propositoPrincipal;
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _hierroCtrl.dispose();
    _ubicacionCtrl.dispose();
    _tanqueCtrl.dispose();
    _precioLecheCtrl.dispose();
    _precioCarneCtrl.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final tanque = double.tryParse(_tanqueCtrl.text.trim()) ?? 2000.0;
    final pLeche = double.tryParse(_precioLecheCtrl.text.trim()) ?? 0.45;
    final pCarne = double.tryParse(_precioCarneCtrl.text.trim()) ?? 1.85;

    setState(() => _guardando = true);
    try {
      final enNube = await widget.vm.guardarParametrosFinca(
        ConfiguracionFinca(
          nombreFinca: _nombreCtrl.text.trim(),
          hierroOficial: _hierroCtrl.text.trim(),
          propositoPrincipal: _proposito,
          ubicacion: _ubicacionCtrl.text.trim(),
          capacidadTanqueLitros: tanque,
          precioRefLeche: pLeche,
          precioRefCarneKg: pCarne,
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enNube
                  ? '⚙️ Configuración guardada y respaldada en la Base de Datos.'
                  : '📱 Configuración guardada en el teléfono. Se enviará automáticamente a la Base de Datos cuando haya conexión.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('🚫 $e')));
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _dialogoNuevaRaza() async {
    final ctrl = TextEditingController();
    final nombre = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🧬 Registrar Nueva Raza'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nombre de la Raza o Cruce *',
            hintText: 'Ej: Girolando F1, Nelore...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Guardar Raza'),
          ),
        ],
      ),
    );
    if (nombre != null && nombre.isNotEmpty) {
      try {
        await widget.vm.agregarNuevaRaza(nombre);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('✅ Raza "$nombre" agregada al catálogo.')),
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
    final razas = widget.vm.razas;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
      children: [
        const Text(
          '⚙️ Configuración General de la Finca',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AgroColors.textMain,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Define el nombre del hato, el Hierro Oficial predeterminado, el catálogo de razas y los precios de referencia.',
          style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
        ),
        const SizedBox(height: 16),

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
                '🏡 Parámetros Maestros del Hato',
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
                  labelText: 'Nombre de la Finca / Hato *',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _hierroCtrl,
                decoration: const InputDecoration(
                  labelText: 'Hierro Oficial Predeterminado *',
                  hintText: 'Iniciales o figura de propiedad',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: ['Doble Propósito', 'Leche', 'Carne']
                        .contains(_proposito)
                    ? _proposito
                    : 'Doble Propósito',
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Propósito Principal *',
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
                decoration: const InputDecoration(
                  labelText: 'Ubicación / Municipio',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _tanqueCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Capacidad Tanque Leche (L) *',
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
                        labelText: 'Ref. Leche (\$/L) *',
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
                        labelText: 'Ref. Carne (\$/Kg) *',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _guardando ? null : _guardar,
                child: Text(
                  _guardando
                      ? 'Guardando...'
                      : '💾 Guardar Configuración del Sistema',
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // Catálogo Extensible de Razas
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AgroColors.borderMedium, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      '🧬 Catálogo Maestro de Razas',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(120, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: _dialogoNuevaRaza,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Nueva Raza'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: razas
                    .map(
                      (r) => Chip(
                        backgroundColor: r.esPersonalizada
                            ? AgroColors.primaryLight
                            : AgroColors.bgApp,
                        label: Text(
                          '🧬 ${r.nombreRaza}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
