import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';
import 'hoja_vida_sheet.dart';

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
                      ...resultados.map(
                        (a) => InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => mostrarHojaVidaAnimal(context, vm, a),
                          child: _AnimalSemaphoreCard(animal: a),
                        ),
                      ),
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
                Builder(
                  builder: (context) {
                    final cards = _buildFieldCards();
                    return Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: cards[0]),
                            const SizedBox(width: 12),
                            Expanded(child: cards[1]),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: cards[2]),
                            const SizedBox(width: 12),
                            Expanded(child: cards[3]),
                          ],
                        ),
                      ],
                    );
                  },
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
                                  '⏳ ${op.tipoOperacion} • ${_resumenColaItem(op)}',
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

  String _resumenColaItem(OperacionColaCampo op) {
    final p = op.payload;
    switch (op.tipoOperacion) {
      case 'ORDENO':
        return 'Animal #${p['numero_identificador'] ?? ''} (${p['cantidad_litros'] ?? ''} L)';
      case 'PESAJE':
        return 'Animal #${p['numero_identificador'] ?? ''} (${p['peso_kg'] ?? ''} kg)';
      case 'SANIDAD':
        return '${p['producto_usado'] ?? 'Evento'}';
      case 'REPRODUCCION':
        final cr = p['datos_cria'] as Map<String, dynamic>?;
        final suf = cr != null ? ' -> Cría #${cr['numero_identificador']}' : '';
        return '${p['tipo_evento'] ?? 'Evento'} #${p['numero_hembra'] ?? ''}$suf';
      default:
        return 'Pendiente de subir';
    }
  }

  List<Widget> _buildFieldCards() {
    return [
      _FieldActionCard(
        emoji: '🥛',
        titulo: 'Registrar Ordeño Diario',
        subtitulo: 'Individual o planilla de vaquera (Mañana / Tarde)',
        destacado: true,
        onTap: () => widget.vm.navegarA(ModuloActivo.ordenoTanque),
      ),
      _FieldActionCard(
        emoji: '⚖️',
        titulo: 'Registrar Pesaje en Manga',
        subtitulo: 'Peso vivo en báscula y cálculo automático de GDP',
        onTap: () => widget.vm.navegarA(ModuloActivo.pesajeCarne),
      ),
      _FieldActionCard(
        emoji: '🩺',
        titulo: 'Sanidad y Tiempos de Retiro',
        subtitulo: 'Vacunas INSAI, tratamientos y bloqueo sanitario',
        onTap: () => widget.vm.navegarA(ModuloActivo.sanidadRetiros),
      ),
      _FieldActionCard(
        emoji: '🧬',
        titulo: 'Reproducción y Partos',
        subtitulo: 'Preñez, secado y parto con alta automática de cría',
        onTap: () => widget.vm.navegarA(ModuloActivo.reproduccionPartos),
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: destacado
                  ? AgroColors.primaryBorder
                  : AgroColors.borderMedium,
              width: 1.6,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 5,
                height: 54,
                decoration: BoxDecoration(
                  color: AgroColors.primary,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 11),
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AgroColors.primaryLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AgroColors.primaryBorder),
                ),
                alignment: Alignment.center,
                child: Text(emoji, style: const TextStyle(fontSize: 27)),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AgroColors.textMuted,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.arrow_forward_ios,
                size: 16,
                color: AgroColors.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
