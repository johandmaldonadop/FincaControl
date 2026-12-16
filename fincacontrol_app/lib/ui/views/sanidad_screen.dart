import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

class SanidadScreen extends StatefulWidget {
  final AppViewModel vm;
  const SanidadScreen({super.key, required this.vm});

  @override
  State<SanidadScreen> createState() => _SanidadScreenState();
}

class _SanidadScreenState extends State<SanidadScreen> {
  // 0: Registrar Evento | 1: Cuarentena e Historial
  int _tabActiva = 0;
  bool _modoPorLote = false;

  String? _numAnimalIndividual;
  final Set<String> _numerosSeleccionadosLote = {};

  String _tipoEvento = 'Antibiótico';
  final _productoCtrl = TextEditingController();
  final _retiroLecheCtrl = TextEditingController(text: '0');
  final _retiroCarneCtrl = TextEditingController(text: '0');
  final _dosisCtrl = TextEditingController();
  bool _guardando = false;

  static const List<String> _tiposEvento = [
    'Antibiótico',
    'Desparasitación',
    'Vacunación Oficial (INSAI)',
    'Antiinflamatorio',
    'Prueba Diagnóstica',
    'Vitaminización / Otro',
  ];

  @override
  void dispose() {
    _productoCtrl.dispose();
    _retiroLecheCtrl.dispose();
    _retiroCarneCtrl.dispose();
    _dosisCtrl.dispose();
    super.dispose();
  }

  void _aplicarPresetVademecum(ProductoVademecum p) {
    setState(() {
      _tipoEvento = p.tipoEvento;
      _productoCtrl.text = p.nombreProducto;
      _retiroLecheCtrl.text = p.diasRetiroLeche.toString();
      _retiroCarneCtrl.text = p.diasRetiroCarne.toString();
    });
  }

  void _seleccionarGrupoRapido(
    List<AnimalCache> todos,
    bool Function(AnimalCache) filtro,
  ) {
    setState(() {
      _numerosSeleccionadosLote
        ..clear()
        ..addAll(todos.where(filtro).map((a) => a.numeroIdentificador));
    });
  }

  Future<void> _guardarEventoSanitario(List<AnimalCache> todos) async {
    final prod = _productoCtrl.text.trim();
    if (prod.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Indica el medicamento, vacuna o prueba aplicada.'),
        ),
      );
      return;
    }

    final dLeche = int.tryParse(_retiroLecheCtrl.text.trim()) ?? 0;
    final dCarne = int.tryParse(_retiroCarneCtrl.text.trim()) ?? 0;
    if (dLeche < 0 || dCarne < 0) return;

    List<AnimalCache> objetivos = [];
    if (_modoPorLote) {
      objetivos = todos
          .where((a) => _numerosSeleccionadosLote.contains(a.numeroIdentificador))
          .toList();
    } else {
      final sel = _numAnimalIndividual ??
          (todos.isNotEmpty ? todos.first.numeroIdentificador : null);
      if (sel != null) {
        objetivos =
            todos.where((a) => a.numeroIdentificador == sel).toList();
      }
    }

    if (objetivos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Selecciona al menos un animal del padrón activo.'),
        ),
      );
      return;
    }

    setState(() => _guardando = true);
    try {
      final hoyIso = DateTime.now().toIso8601String().substring(0, 10);
      final (creados, enNube) = await widget.vm.registrarEventoSanitario(
        animalesTratados: objetivos,
        tipoEvento: _tipoEvento,
        productoUsado: prod,
        diasRetiroLeche: dLeche,
        diasRetiroCarne: dCarne,
        fechaAplicacionIso: hoyIso,
        dosisVia: _dosisCtrl.text.trim(),
      );

      _productoCtrl.clear();
      _dosisCtrl.clear();
      _numerosSeleccionadosLote.clear();

      if (mounted) {
        final tieneRetiro = dLeche > 0 || dCarne > 0;
        setState(() => _tabActiva = 1);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enNube
                  ? '✅ Evento aplicado a ${creados.length} res(es)${tieneRetiro ? " — Semáforo de Retiro ACTIVADO" : ""} y respaldado en la nube.'
                  : '📱 Guardado en el teléfono (${creados.length} res(es))${tieneRetiro ? " — Retiro O(1) activo de inmediato" : ""}. Se subirá al detectar red.',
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

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final todos = vm.repo.listaPadronMemoria;
    final enCuarentena = todos.where((a) => a.tieneRetiroActivo).toList();
    final historial = vm.historialSanidad;

    return RefreshIndicator(
      onRefresh: vm.refrescarVistaActual,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '🩺 Sanidad y Tiempos de Retiro',
                      style: TextStyle(
                        fontSize: 18.5,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Vacunas INSAI, tratamientos y bloqueo preventivo de leche/carne',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AgroColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: enCuarentena.isNotEmpty
                      ? AgroColors.dangerBg
                      : AgroColors.successBg,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: enCuarentena.isNotEmpty
                        ? AgroColors.dangerBorder
                        : AgroColors.successBorder,
                  ),
                ),
                child: Text(
                  '🚨 ${enCuarentena.length} en Retiro',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: enCuarentena.isNotEmpty
                        ? AgroColors.dangerText
                        : AgroColors.successText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Selector de sub-vistas
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AgroColors.borderMedium),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _TabPillSanidad(
                    label: '💉 Aplicar Evento',
                    activo: _tabActiva == 0,
                    onTap: () => setState(() => _tabActiva = 0),
                  ),
                ),
                Expanded(
                  child: _TabPillSanidad(
                    label: '🚨 Retiros (${enCuarentena.length}) / Historial',
                    activo: _tabActiva == 1,
                    onTap: () => setState(() => _tabActiva = 1),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          if (_tabActiva == 0)
            _construirFormularioSanidad(todos)
          else
            _construirVistaCuarentenaEHistorial(enCuarentena, historial),
        ],
      ),
    );
  }

  Widget _construirFormularioSanidad(List<AnimalCache> todos) {
    if (todos.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AgroColors.borderSubtle),
        ),
        child: const Text(
          '⚠️ Primero registra animales en el módulo 🐄 Ganado (Censo) para poder aplicarles vacunas o tratamientos.',
          style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
        ),
      );
    }

    final selIndiv =
        todos.any((a) => a.numeroIdentificador == _numAnimalIndividual)
            ? _numAnimalIndividual!
            : todos.first.numeroIdentificador;

    final dLeche = int.tryParse(_retiroLecheCtrl.text.trim()) ?? 0;
    final dCarne = int.tryParse(_retiroCarneCtrl.text.trim()) ?? 0;
    final hoy = DateTime.now();
    final finLecheIso =
        hoy.add(Duration(days: dLeche)).toIso8601String().substring(0, 10);
    final finCarneIso =
        hoy.add(Duration(days: dCarne)).toIso8601String().substring(0, 10);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AgroColors.primaryBorder, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Selector Individual vs Lote Colectivo
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor:
                        !_modoPorLote ? AgroColors.primaryLight : Colors.white,
                    side: BorderSide(
                      color: !_modoPorLote
                          ? AgroColors.primary
                          : AgroColors.borderMedium,
                      width: !_modoPorLote ? 2 : 1.2,
                    ),
                  ),
                  onPressed: () => setState(() => _modoPorLote = false),
                  child: const Text('🐄 Individual'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor:
                        _modoPorLote ? AgroColors.primaryLight : Colors.white,
                    side: BorderSide(
                      color: _modoPorLote
                          ? AgroColors.primary
                          : AgroColors.borderMedium,
                      width: _modoPorLote ? 2 : 1.2,
                    ),
                  ),
                  onPressed: () => setState(() => _modoPorLote = true),
                  child: const Text('📋 Lote Colectivo'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (!_modoPorLote)
            DropdownButtonFormField<String>(
              key: ValueKey('san_ind_$selIndiv'),
              initialValue: selIndiv,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Animal Tratado (#N° Identificador) *',
              ),
              items: todos
                  .map(
                    (a) => DropdownMenuItem(
                      value: a.numeroIdentificador,
                      child: Text(
                        '#${a.numeroIdentificador} ${a.nombreAlias} (${a.condicionFisiologica})',
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _numAnimalIndividual = v);
              },
            )
          else ...[
            Text(
              'Seleccionados en lote: ${_numerosSeleccionadosLote.length} de ${todos.length}',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AgroColors.primaryDark,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: const Text('Todo el Rebaño'),
                  onPressed: () =>
                      _seleccionarGrupoRapido(todos, (_) => true),
                ),
                ActionChip(
                  label: const Text('Vacas Paridas'),
                  onPressed: () => _seleccionarGrupoRapido(
                    todos,
                    (a) =>
                        a.condicionFisiologica.toLowerCase().contains('parida'),
                  ),
                ),
                ActionChip(
                  label: const Text('Crías / Levante'),
                  onPressed: () => _seleccionarGrupoRapido(
                    todos,
                    (a) => a.esCriaOLevante,
                  ),
                ),
                ActionChip(
                  label: const Text('Limpiar'),
                  onPressed: () =>
                      setState(() => _numerosSeleccionadosLote.clear()),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: todos.map((a) {
                final sel =
                    _numerosSeleccionadosLote.contains(a.numeroIdentificador);
                return FilterChip(
                  selected: sel,
                  selectedColor: AgroColors.primaryLight,
                  label: Text('#${a.numeroIdentificador} ${a.nombreAlias}'),
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _numerosSeleccionadosLote.add(a.numeroIdentificador);
                      } else {
                        _numerosSeleccionadosLote.remove(a.numeroIdentificador);
                      }
                    });
                  },
                );
              }).toList(),
            ),
          ],

          const SizedBox(height: 16),
          const Text(
            '⚡ Vademécum Rápido INSAI / Veterinario (1 toque):',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: ProductoVademecum.catalogoReferencia
                .map(
                  (p) => ActionChip(
                    label: Text(
                      p.etiquetaChip,
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: () => _aplicarPresetVademecum(p),
                  ),
                )
                .toList(),
          ),

          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            key: ValueKey('tipo_$_tipoEvento'),
            initialValue: _tiposEvento.contains(_tipoEvento)
                ? _tipoEvento
                : _tiposEvento.first,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Tipo de Evento Sanitario *',
            ),
            items: _tiposEvento
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _tipoEvento = v);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _productoCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Producto / Vacuna / Principio Activo *',
              hintText: 'Ej: Oxitetraciclina L.A., Vacuna Aftosa...',
            ),
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _retiroLecheCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Retiro Leche (días) *',
                    suffixIcon: Tooltip(
                      message:
                          'Días posteriores durante los cuales la leche no debe entrar al tanque comercial.',
                      triggerMode: TooltipTriggerMode.tap,
                      child: Icon(Icons.info_outline, size: 18),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _retiroCarneCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Retiro Carne (días) *',
                    suffixIcon: Tooltip(
                      message:
                          'Días posteriores durante los cuales se prohíbe el beneficio en matadero.',
                      triggerMode: TooltipTriggerMode.tap,
                      child: Icon(Icons.info_outline, size: 18),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _dosisCtrl,
            decoration: const InputDecoration(
              labelText: 'Dosis y Vía (Opcional)',
              hintText: 'Ej: 10 ml IM profunda',
            ),
          ),
          const SizedBox(height: 12),

          // Previsualización en vivo del semáforo resultante
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (dLeche > 0 || dCarne > 0)
                  ? AgroColors.dangerBg
                  : AgroColors.successBg,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: (dLeche > 0 || dCarne > 0)
                    ? AgroColors.dangerBorder
                    : AgroColors.successBorder,
              ),
            ),
            child: Text(
              (dLeche > 0 || dCarne > 0)
                  ? '🚨 Activará Bloqueo Sanitario:\n• Leche en descarte hasta: $finLecheIso\n• Carne bloqueada para canal hasta: $finCarneIso'
                  : '🟢 Sin días de carencia (0 días): leche y carne permanecen aptas.',
              style: TextStyle(
                fontSize: 12.8,
                fontWeight: FontWeight.w700,
                color: (dLeche > 0 || dCarne > 0)
                    ? AgroColors.dangerText
                    : AgroColors.successText,
              ),
            ),
          ),

          const SizedBox(height: 16),
          ElevatedButton(
            onPressed:
                _guardando ? null : () => _guardarEventoSanitario(todos),
            child: Text(
              _guardando
                  ? 'Registrando...'
                  : '💉 Guardar Evento Sanitario',
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirVistaCuarentenaEHistorial(
    List<AnimalCache> enCuarentena,
    List<EventoSanitarioItem> historial,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '🚨 Animales con Tiempo de Retiro Vigente',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AgroColors.textMain,
          ),
        ),
        const SizedBox(height: 8),
        if (enCuarentena.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AgroColors.borderSubtle),
            ),
            child: const Text(
              '🟢 Ningún animal activo tiene restricciones de leche o carne en este momento.',
              style: TextStyle(fontSize: 13.5, color: AgroColors.successText),
            ),
          )
        else
          ...enCuarentena.map(
            (a) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: AgroColors.dangerBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AgroColors.dangerBorder, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '🚨 #${a.numeroIdentificador} ${a.nombreAlias} (${a.condicionFisiologica})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AgroColors.dangerText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Leche bloqueada hasta: ${a.retiroLecheHasta ?? "Libre"} • Carne bloqueada hasta: ${a.retiroCarneHasta ?? "Libre"}',
                    style: const TextStyle(
                      fontSize: 12.8,
                      fontWeight: FontWeight.w600,
                      color: AgroColors.textMain,
                    ),
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 20),
        const Text(
          '📜 Bitácora Sanitaria Reciente',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AgroColors.textMain,
          ),
        ),
        const SizedBox(height: 8),
        if (historial.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AgroColors.borderSubtle),
            ),
            child: const Text(
              'Aún no se han registrado vacunaciones ni tratamientos.',
              style: TextStyle(fontSize: 13.5, color: AgroColors.textMuted),
            ),
          )
        else
          ...historial.map(
            (ev) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AgroColors.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '#${ev.numeroIdentificador} ${ev.nombreAlias} • ${ev.productoUsado}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.textMain,
                          ),
                        ),
                      ),
                      Text(
                        ev.fechaAplicacion.length >= 10
                            ? ev.fechaAplicacion.substring(0, 10)
                            : ev.fechaAplicacion,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AgroColors.textDim,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${ev.tipoEvento} • Retiro Leche: ${ev.diasRetiroLeche}d (${ev.fechaFinRetiroLeche}) | Carne: ${ev.diasRetiroCarne}d (${ev.fechaFinRetiroCarne})',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AgroColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _TabPillSanidad extends StatelessWidget {
  final String label;
  final bool activo;
  final VoidCallback onTap;

  const _TabPillSanidad({
    required this.label,
    required this.activo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: activo ? AgroColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.8,
            fontWeight: FontWeight.w800,
            color: activo ? Colors.white : AgroColors.textMuted,
          ),
        ),
      ),
    );
  }
}
