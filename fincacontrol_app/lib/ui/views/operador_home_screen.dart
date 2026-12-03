import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

class OperadorHomeScreen extends StatefulWidget {
  final AppViewModel vm;
  final void Function(String nombreModulo) onModuloPendiente;

  const OperadorHomeScreen({
    super.key,
    required this.vm,
    required this.onModuloPendiente,
  });

  @override
  State<OperadorHomeScreen> createState() => _OperadorHomeScreenState();
}

class _OperadorHomeScreenState extends State<OperadorHomeScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _abrirCapturaPruebaCola() async {
    final animales = widget.vm.repo.listaPadronMemoria;
    String numSeleccionado =
        animales.isNotEmpty ? animales.first.numeroIdentificador : '042';
    final litrosCtrl = TextEditingController(text: '12.5');
    String jornada = 'Mañana';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('🥛 Captura Rápida de Ordeño'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.vm.enLinea
                    ? '🟢 En Línea: se enviará directo a SQLite Cloud.'
                    : '🟠 Sin Señal: se guardará en SQLite local (cola_envios_campo FIFO).',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: widget.vm.enLinea
                      ? AgroColors.successText
                      : AgroColors.warningText,
                ),
              ),
              const SizedBox(height: 12),
              if (animales.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: numSeleccionado,
                  decoration: const InputDecoration(
                    labelText: 'Vaca (Caché Local) *',
                  ),
                  items: animales
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.numeroIdentificador,
                          child: Text(
                            '#${a.numeroIdentificador} ${a.nombreAlias}${a.enRetiroLeche ? ' 🚨 (Retiro)' : ''}',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => numSeleccionado = v);
                  },
                ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: jornada,
                decoration: const InputDecoration(labelText: 'Jornada *'),
                items: const [
                  DropdownMenuItem(value: 'Mañana', child: Text('Mañana')),
                  DropdownMenuItem(value: 'Tarde', child: Text('Tarde')),
                ],
                onChanged: (v) {
                  if (v != null) setModalState(() => jornada = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: litrosCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Litros Medidos (L) *',
                ),
              ),
              if (widget.vm.repo.animalEnRetiroO1(numSeleccionado)) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AgroColors.dangerBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AgroColors.dangerBorder),
                  ),
                  child: const Text(
                    '🚨 ALERTA SANITARIA O(1): Esta vaca tiene retiro vigente. La leche irá a DESCARTE sin entrar al tanque.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AgroColors.dangerText,
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      final litros = double.tryParse(litrosCtrl.text.trim()) ?? 0.0;
      if (litros <= 0) return;
      try {
        final msg = await widget.vm.registrarCapturaRapidaPruebaCola(
          numeroAnimal: numSeleccionado,
          litros: litros,
          jornada: jornada,
        );
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(msg)));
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
    final vm = widget.vm;
    final resultados = vm.resultadosCorral;
    final cola = vm.colaPendiente;

    return LayoutBuilder(
      builder: (context, constraints) {
        final esAncha = constraints.maxWidth >= 700;

        return RefreshIndicator(
          onRefresh: vm.refrescarVistaActual,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
            children: [
              // Cabecera de Sesión Operativa
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '📱 Terminal de Carga en Campo',
                          style: TextStyle(
                            fontSize: 18.5,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.textMain,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Consulta en corral sin internet y captura rápida de faena',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AgroColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AgroColors.warningBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AgroColors.warningBorder),
                    ),
                    child: Text(
                      '👷 ${vm.usuarioActual?.cargoFinca ?? 'Operador'}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.warningText,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // 1. Buscador Instantáneo en Corral sobre SQLite Local + Hash Map O(1)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AgroColors.primaryBorder, width: 2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '🔍 Buscador Instantáneo en Corral (Caché Local)',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _searchCtrl,
                      onChanged: vm.actualizarBusquedaCorral,
                      decoration: InputDecoration(
                        hintText:
                            'Escribe N° Identificador (ej. 042, 104) o nombre...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  vm.actualizarBusquedaCorral('');
                                },
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _CorralFilterChip(
                          label: '🐄 Todas (${vm.repo.listaPadronMemoria.length})',
                          activo: vm.filtroChipCorral == 'TODAS',
                          onTap: () {
                            _searchCtrl.clear();
                            vm.seleccionarChipCorral('TODAS');
                          },
                        ),
                        _CorralFilterChip(
                          label: '🥛 Vacas Paridas',
                          activo: vm.filtroChipCorral == 'PARIDAS',
                          onTap: () => vm.seleccionarChipCorral('PARIDAS'),
                        ),
                        _CorralFilterChip(
                          label: '🚨 En Retiro',
                          activo: vm.filtroChipCorral == 'RETIRO',
                          onTap: () => vm.seleccionarChipCorral('RETIRO'),
                        ),
                        _CorralFilterChip(
                          label: '🤰 Preñadas',
                          activo: vm.filtroChipCorral == 'PRENADAS',
                          onTap: () => vm.seleccionarChipCorral('PRENADAS'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (resultados.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'No se encontraron animales que coincidan con el filtro.',
                          style: TextStyle(color: AgroColors.textMuted),
                        ),
                      )
                    else
                      ...resultados.map((a) => _AnimalSemaphoreCard(animal: a)),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // 2. Las 4 Tarjetas Táctiles Grandes de Faena Diaria
              const Text(
                '⚡ Acciones de Faena en Campo',
                style: TextStyle(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 10),

              if (esAncha)
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 2.6,
                  children: _buildFieldCards(),
                )
              else
                Column(
                  children: _buildFieldCards()
                      .map(
                        (w) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: w,
                        ),
                      )
                      .toList(),
                ),

              const SizedBox(height: 20),

              // 3. Buzón Offline FIFO (cola_envios_campo en SQLite Local)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AgroColors.borderMedium, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '📤 Cola Offline Local (${cola.length})',
                            style: const TextStyle(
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
                          onPressed: cola.isEmpty
                              ? null
                              : () async {
                                  final n = await vm.sincronizarColaAhora();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '🔄 $n registro(s) subidos en orden FIFO a SQLite Cloud.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                          icon: const Icon(Icons.sync, size: 18),
                          label: const Text('Enviar Cola'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (cola.isEmpty)
                      const Text(
                        '✅ Buzón local vacío: todos los registros del teléfono están sincronizados con el Servidor Central.',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: AgroColors.textMuted,
                        ),
                      )
                    else
                      ...cola.map(
                        (op) => Container(
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AgroColors.warningBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AgroColors.warningBorder),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '⏳ ${op.tipoOperacion} • Animal #${op.payload['numero_identificador'] ?? ''} (${op.payload['cantidad_litros'] ?? ''} L)',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AgroColors.warningText,
                                  ),
                                ),
                              ),
                              const Text(
                                'FIFO Local',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AgroColors.warningText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildFieldCards() {
    return [
      _FieldActionCard(
        emoji: '🥛',
        titulo: 'Registrar Ordeño Diario',
        subtitulo: 'Captura rápida Mañana/Tarde (Online o Cola Offline)',
        destacado: true,
        onTap: _abrirCapturaPruebaCola,
      ),
      _FieldActionCard(
        emoji: '⚖️',
        titulo: 'Registrar Pesaje en Manga',
        subtitulo: 'Peso vivo en báscula y cálculo automático de GDP',
        onTap: () => widget.onModuloPendiente('Carne y Pesaje'),
      ),
      _FieldActionCard(
        emoji: '🩺',
        titulo: 'Sanidad y Tiempos de Retiro',
        subtitulo: 'Vacunas, tratamientos y bloqueo sanitario',
        onTap: () => widget.onModuloPendiente('Sanidad y Retiro'),
      ),
      _FieldActionCard(
        emoji: '🧬',
        titulo: 'Reproducción y Partos',
        subtitulo: 'Preñez, secado y parto con alta automática de cría',
        onTap: () => widget.onModuloPendiente('Reproducción y Partos'),
      ),
    ];
  }
}

class _CorralFilterChip extends StatelessWidget {
  final String label;
  final bool activo;
  final VoidCallback onTap;

  const _CorralFilterChip({
    required this.label,
    required this.activo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: activo ? AgroColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: activo ? AgroColors.primary : AgroColors.borderMedium,
            width: 1.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: activo ? Colors.white : AgroColors.textMain,
          ),
        ),
      ),
    );
  }
}

class _AnimalSemaphoreCard extends StatelessWidget {
  final AnimalCache animal;
  const _AnimalSemaphoreCard({required this.animal});

  @override
  Widget build(BuildContext context) {
    final bloq = animal.tieneRetiroActivo;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: bloq ? AgroColors.dangerBg : AgroColors.successBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: bloq ? AgroColors.dangerBorder : AgroColors.successBorder,
          width: 1.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '#${animal.numeroIdentificador} ${animal.nombreAlias}',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  bloq
                      ? '🚨 BLOQUEO SANITARIO: EN RETIRO'
                      : '✅ APTO (SIN RETIRO)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: bloq ? AgroColors.dangerText : AgroColors.successText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Etapa: ${animal.condicionFisiologica} • Preñada: ${animal.estaPrenada ? 'Sí' : 'No'} • Raza: ${animal.nombreRaza} • Peso: ${animal.ultimoPesoKg.toStringAsFixed(0)} Kg',
            style: const TextStyle(fontSize: 13, color: AgroColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _FieldActionCard extends StatelessWidget {
  final String emoji;
  final String titulo;
  final String subtitulo;
  final bool destacado;
  final VoidCallback onTap;

  const _FieldActionCard({
    required this.emoji,
    required this.titulo,
    required this.subtitulo,
    this.destacado = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border(
              left: const BorderSide(color: AgroColors.primary, width: 6),
              top: BorderSide(
                color: destacado
                    ? AgroColors.primaryBorder
                    : AgroColors.borderMedium,
                width: 1.5,
              ),
              right: BorderSide(
                color: destacado
                    ? AgroColors.primaryBorder
                    : AgroColors.borderMedium,
                width: 1.5,
              ),
              bottom: BorderSide(
                color: destacado
                    ? AgroColors.primaryBorder
                    : AgroColors.borderMedium,
                width: 1.5,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AgroColors.primaryLight,
                  borderRadius: BorderRadius.circular(15),
                ),
                alignment: Alignment.center,
                child: Text(emoji, style: const TextStyle(fontSize: 28)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      titulo,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitulo,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AgroColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 16, color: AgroColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}
