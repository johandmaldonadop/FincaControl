import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

class PesajeCarneScreen extends StatefulWidget {
  final AppViewModel vm;
  const PesajeCarneScreen({super.key, required this.vm});

  @override
  State<PesajeCarneScreen> createState() => _PesajeCarneScreenState();
}

class _PesajeCarneScreenState extends State<PesajeCarneScreen> {
  // 0: Pesar en Manga | 1: Historial y GDP
  int _tabActiva = 0;
  String? _numAnimalSel;
  final _pesoNuevoCtrl = TextEditingController();
  bool _guardando = false;

  @override
  void dispose() {
    _pesoNuevoCtrl.dispose();
    super.dispose();
  }

  Future<void> _guardarPesaje(AnimalCache animal) async {
    final peso = double.tryParse(_pesoNuevoCtrl.text.trim()) ?? 0.0;
    if (peso <= 10 || peso > 1600) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '⚠️ Ingresa un peso vivo coherente en kilogramos (entre 10 kg y 1600 kg).',
          ),
        ),
      );
      return;
    }

    setState(() => _guardando = true);
    try {
      final hoyIso = DateTime.now().toIso8601String().substring(0, 10);
      final (item, sugerencia, enNube) = await widget.vm.registrarPesajeManga(
        animal: animal,
        nuevoPesoKg: peso,
        fechaPesajeIso: hoyIso,
      );
      _pesoNuevoCtrl.clear();

      if (mounted) {
        final msgBase = enNube
            ? '✅ Pesaje registrado: ${item.pesoKg.toStringAsFixed(1)} kg (GDP: ${item.gdpKgDia.toStringAsFixed(3)} kg/d • ${item.desempeno}).'
            : '📱 Pesaje guardado en el teléfono: ${item.pesoKg.toStringAsFixed(1)} kg (GDP: ${item.gdpKgDia.toStringAsFixed(3)} kg/d • ${item.desempeno}).';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              sugerencia != null ? '$msgBase\n$sugerencia' : msgBase,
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
    final pesajes = vm.historialPesajes;

    return RefreshIndicator(
      onRefresh: vm.refrescarVistaActual,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
        children: [
          const Text(
            '⚖️ Control de Carne, Pesajes y GDP',
            style: TextStyle(
              fontSize: 18.5,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Pesaje periódico en báscula o cinta y Ganancia Diaria de Peso (kg/día)',
            style: TextStyle(fontSize: 13.5, color: AgroColors.textMuted),
          ),
          const SizedBox(height: 14),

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
                  child: _TabPillPesaje(
                    label: '⚖️ Pesar en Manga',
                    activo: _tabActiva == 0,
                    onTap: () => setState(() => _tabActiva = 0),
                  ),
                ),
                Expanded(
                  child: _TabPillPesaje(
                    label: '📈 Historial GDP (${pesajes.length})',
                    activo: _tabActiva == 1,
                    onTap: () => setState(() => _tabActiva = 1),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_tabActiva == 0)
            _construirFormularioPesaje(todos)
          else
            _construirHistorialPesajes(pesajes),
        ],
      ),
    );
  }

  Widget _construirFormularioPesaje(List<AnimalCache> todos) {
    if (todos.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AgroColors.borderSubtle),
        ),
        child: const Text(
          '⚠️ No hay animales en el censo activo para pesar.',
          style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
        ),
      );
    }

    final animal = todos.firstWhere(
      (a) => a.numeroIdentificador == _numAnimalSel,
      orElse: () => todos.first,
    );

    final nuevoPeso = double.tryParse(_pesoNuevoCtrl.text.trim());
    final hoyIso = DateTime.now().toIso8601String().substring(0, 10);
    (int, double, String, String?)? preview;
    if (nuevoPeso != null && nuevoPeso > 0) {
      preview = RegistroPesajeItem.calcularMetricasGdp(
        pesoActualKg: nuevoPeso,
        pesoPrevioKg: animal.ultimoPesoKg,
        fechaUltimoPesajeIso: animal.fechaUltimoPesaje,
        fechaNuevaIso: hoyIso,
        condicionActual: animal.condicionFisiologica,
        sexo: animal.sexo,
      );
    }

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
          DropdownButtonFormField<String>(
            key: ValueKey('pes_${animal.numeroIdentificador}_${todos.length}'),
            initialValue: animal.numeroIdentificador,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Ejemplar en Manga (#N° ID) *',
            ),
            items: todos
                .map(
                  (a) => DropdownMenuItem(
                    value: a.numeroIdentificador,
                    child: Text(
                      '#${a.numeroIdentificador} ${a.nombreAlias} • ${a.condicionFisiologica} (${a.ultimoPesoKg.toStringAsFixed(0)} kg)',
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _numAnimalSel = v);
            },
          ),
          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AgroColors.bgApp,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: AgroColors.borderSubtle),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Peso Anterior: ${animal.ultimoPesoKg.toStringAsFixed(1)} kg',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AgroColors.textMain,
                    ),
                  ),
                ),
                Text(
                  animal.condicionFisiologica,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AgroColors.primaryDark,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _pesoNuevoCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Nuevo Peso Vivo en Báscula (kg) *',
              hintText: 'Ej: 365.5',
              prefixIcon: Icon(Icons.scale_outlined),
              suffixIcon: Tooltip(
                message:
                    'GDP (Ganancia Diaria de Peso) = (Peso Actual - Peso Previo) / Días transcurridos.',
                triggerMode: TooltipTriggerMode.tap,
                child: Icon(Icons.info_outline, size: 20),
              ),
            ),
          ),

          if (preview != null) ...[
            const SizedBox(height: 14),
            _TarjetaPreviewGdp(
              diferenciaKg: nuevoPeso! - animal.ultimoPesoKg,
              dias: preview.$1,
              gdp: preview.$2,
              desempeno: preview.$3,
              sugerencia: preview.$4,
            ),
          ],

          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _guardando ? null : () => _guardarPesaje(animal),
            child: Text(
              _guardando
                  ? 'Registrando pesaje...'
                  : '⚖️ Guardar Pesaje y Actualizar GDP',
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirHistorialPesajes(List<RegistroPesajeItem> pesajes) {
    if (pesajes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AgroColors.borderSubtle),
        ),
        child: const Text(
          'Aún no se han registrado controles de pesaje.',
          style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
        ),
      );
    }

    return Column(
      children: pesajes.map((p) {
        final esExcelente = p.desempeno == 'Excelente';
        final esEstancado = p.desempeno == 'Estancado';
        final badgeColor = esExcelente
            ? AgroColors.successText
            : (esEstancado ? AgroColors.warningText : AgroColors.tankText);
        final badgeBg = esExcelente
            ? AgroColors.successBg
            : (esEstancado ? AgroColors.warningBg : AgroColors.tankBg);

        return Container(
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
                      '#${p.numeroIdentificador} ${p.nombreAlias} • ${p.pesoKg.toStringAsFixed(1)} kg',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${p.gdpKgDia >= 0 ? "+" : ""}${p.gdpKgDia.toStringAsFixed(3)} kg/d • ${p.desempeno}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${p.fechaPesaje} • Previo: ${p.pesoPrevioKg.toStringAsFixed(1)} kg (${p.diasTranscurridos} días)',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AgroColors.textMuted,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _TarjetaPreviewGdp extends StatelessWidget {
  final double diferenciaKg;
  final int dias;
  final double gdp;
  final String desempeno;
  final String? sugerencia;

  const _TarjetaPreviewGdp({
    required this.diferenciaKg,
    required this.dias,
    required this.gdp,
    required this.desempeno,
    this.sugerencia,
  });

  @override
  Widget build(BuildContext context) {
    final alerta = desempeno == 'Estancado';
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: alerta ? AgroColors.warningBg : AgroColors.successBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: alerta ? AgroColors.warningBorder : AgroColors.successBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '📊 Cálculo Automático GDP: ${gdp >= 0 ? "+" : ""}${gdp.toStringAsFixed(3)} kg/día ($desempeno)',
            style: TextStyle(
              fontSize: 13.8,
              fontWeight: FontWeight.w800,
              color: alerta ? AgroColors.warningText : AgroColors.successText,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Variación: ${diferenciaKg >= 0 ? "+" : ""}${diferenciaKg.toStringAsFixed(1)} kg en $dias día(s)',
            style: const TextStyle(
              fontSize: 12.5,
              color: AgroColors.textMain,
            ),
          ),
          if (sugerencia != null) ...[
            const SizedBox(height: 6),
            Text(
              '💡 $sugerencia',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AgroColors.primaryDark,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TabPillPesaje extends StatelessWidget {
  final String label;
  final bool activo;
  final VoidCallback onTap;

  const _TabPillPesaje({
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
