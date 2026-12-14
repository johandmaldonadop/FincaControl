import 'package:material_ui/material_ui.dart';

import '../../data/services/api_service.dart';
import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

class FinanzasScreen extends StatefulWidget {
  final AppViewModel vm;
  const FinanzasScreen({super.key, required this.vm});

  @override
  State<FinanzasScreen> createState() => _FinanzasScreenState();
}

class _FinanzasScreenState extends State<FinanzasScreen> {
  int _tabIndex = 0; // 0: Resumen y Costo/L, 1: Registrar, 2: Libro Contable
  String _filtroTipoLibro = 'TODOS'; // 'TODOS' | 'Ingreso' | 'Egreso'

  String _tipoMovimiento = 'Egreso';
  String _categoria = TransaccionFinancieraItem.categoriasEgreso.first;
  final _montoCtrl = TextEditingController();
  final _cantidadCtrl = TextEditingController();
  final _precioUnitCtrl = TextEditingController();
  late final TextEditingController _fechaCtrl;
  final _descCtrl = TextEditingController();
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _fechaCtrl = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
  }

  @override
  void dispose() {
    _montoCtrl.dispose();
    _cantidadCtrl.dispose();
    _precioUnitCtrl.dispose();
    _fechaCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _cambiarTipoMovimiento(String nuevoTipo) {
    final cats = nuevoTipo == 'Ingreso'
        ? TransaccionFinancieraItem.categoriasIngreso
        : TransaccionFinancieraItem.categoriasEgreso;
    setState(() {
      _tipoMovimiento = nuevoTipo;
      _categoria = cats.first;
    });
  }

  void _recalcularMontoDesdeUnitario() {
    final cant = double.tryParse(_cantidadCtrl.text.trim().replaceAll(',', '.'));
    final pu = double.tryParse(_precioUnitCtrl.text.trim().replaceAll(',', '.'));
    if (cant != null && pu != null && cant > 0 && pu > 0) {
      _montoCtrl.text = (cant * pu).toStringAsFixed(2);
    }
  }

  Future<void> _elegirFecha() async {
    final inicial = DateTime.tryParse(_fechaCtrl.text.trim()) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (picked != null) {
      setState(() {
        _fechaCtrl.text = picked.toIso8601String().substring(0, 10);
      });
    }
  }

  Future<void> _guardarMovimiento() async {
    final monto =
        double.tryParse(_montoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final desc = _descCtrl.text.trim();
    if (monto <= 0 || desc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Ingresa un monto mayor a 0 y una descripción.'),
        ),
      );
      return;
    }

    setState(() => _guardando = true);
    try {
      final (item, enNube) = await widget.vm.registrarTransaccionFinanciera(
        tipoMovimiento: _tipoMovimiento,
        categoria: _categoria,
        monto: monto,
        fechaTransaccionIso: _fechaCtrl.text.trim(),
        descripcion: desc,
      );
      _montoCtrl.clear();
      _cantidadCtrl.clear();
      _precioUnitCtrl.clear();
      _descCtrl.clear();
      if (!mounted) return;
      final syncMsg = enNube
          ? 'sincronizado en SQLite Cloud'
          : 'guardado en Teléfono (Cola FIFO)';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '💰 ${item.tipoMovimiento} de \$${item.monto.toStringAsFixed(2)} (${item.categoria}) $syncMsg.',
          ),
        ),
      );
      setState(() => _tabIndex = 0);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AgroColors.dangerText,
          content: Text('⛔ ${e.message}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final kpis = vm.resumenFinanciero;
    final libro = vm.libroFinanciero;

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
                      '💰 Caja y Costos Directos',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Flujo de caja operativo, rentabilidad y costo unitario por litro (\$/L)',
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
                  color: AgroColors.warningBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AgroColors.warningBorder),
                ),
                child: const Text(
                  '🔒 Solo Admin',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AgroColors.warningText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Pestañas
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AgroColors.borderMedium),
            ),
            child: Row(
              children: [
                _FinTabPill(
                  label: '📊 Resumen',
                  activo: _tabIndex == 0,
                  onTap: () => setState(() => _tabIndex = 0),
                ),
                _FinTabPill(
                  label: '➕ Registrar',
                  activo: _tabIndex == 1,
                  onTap: () => setState(() => _tabIndex = 1),
                ),
                _FinTabPill(
                  label: '📒 Libro (${libro.length})',
                  activo: _tabIndex == 2,
                  onTap: () => setState(() => _tabIndex = 2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_tabIndex == 0)
            _buildTabResumen(vm, kpis, libro)
          else if (_tabIndex == 1)
            _buildTabRegistrar()
          else
            _buildTabLibro(libro),
        ],
      ),
    );
  }

  Widget _buildTabResumen(
    AppViewModel vm,
    ResumenFinancieroKpis kpis,
    List<TransaccionFinancieraItem> libro,
  ) {
    final precioRefLeche = vm.configuracion.precioRefLeche;
    final margenLitro = precioRefLeche - kpis.costoDirectoPorLitro;
    final esRentableLeche =
        kpis.totalLitrosProducidos > 0 && margenLitro >= 0;

    // Desglose de egresos por categoría
    final Map<String, double> egresosPorCat = {};
    for (final t in libro) {
      if (!t.esIngreso) {
        egresosPorCat[t.categoria] =
            (egresosPorCat[t.categoria] ?? 0.0) + t.monto;
      }
    }
    final catsOrdenadas = egresosPorCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 2x2 KPIs financieros
        Row(
          children: [
            Expanded(
              child: _FinKpiCard(
                label: '💵 Ingresos Totales',
                value: '\$${kpis.totalIngresos.toStringAsFixed(2)}',
                meta: 'Ventas leche, canal y otros',
                bg: AgroColors.successBg,
                border: AgroColors.successBorder,
                valueColor: AgroColors.successText,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FinKpiCard(
                label: '🧾 Egresos Directos',
                value: '\$${kpis.totalEgresos.toStringAsFixed(2)}',
                meta: 'Insumos, sanidad y mano de obra',
                bg: AgroColors.dangerBg,
                border: AgroColors.dangerBorder,
                valueColor: AgroColors.dangerText,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _FinKpiCard(
                label: '📈 Utilidad Neta',
                value: '\$${kpis.utilidadNeta.toStringAsFixed(2)}',
                meta: 'Margen operativo: ${kpis.margenOperativoPct.toStringAsFixed(1)}%',
                bg: kpis.utilidadNeta >= 0
                    ? AgroColors.primaryLight
                    : AgroColors.dangerBg,
                border: kpis.utilidadNeta >= 0
                    ? AgroColors.primaryBorder
                    : AgroColors.dangerBorder,
                valueColor: kpis.utilidadNeta >= 0
                    ? AgroColors.primaryDark
                    : AgroColors.dangerText,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FinKpiCard(
                label: '🥛 Costo Directo / Litro',
                value: '\$${kpis.costoDirectoPorLitro.toStringAsFixed(3)}/L',
                meta: '${kpis.totalLitrosProducidos.toStringAsFixed(1)} L producidos',
                bg: AgroColors.tankBg,
                border: AgroColors.tankBorder,
                valueColor: AgroColors.tankText,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Semáforo de rentabilidad lechera
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: kpis.totalLitrosProducidos == 0
                ? Colors.white
                : (esRentableLeche ? AgroColors.successBg : AgroColors.warningBg),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: kpis.totalLitrosProducidos == 0
                  ? AgroColors.borderMedium
                  : (esRentableLeche
                      ? AgroColors.successBorder
                      : AgroColors.warningBorder),
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '⚖️ Punto de Equilibrio Lechero',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                kpis.totalLitrosProducidos == 0
                    ? 'Registra ordeños y gastos operativos para calcular automáticamente tu costo directo por litro frente al precio de referencia (\$${precioRefLeche.toStringAsFixed(2)}/L).'
                    : (esRentableLeche
                        ? '✅ Operación rentable: tu precio ref. (\$${precioRefLeche.toStringAsFixed(2)}/L) supera el costo directo (\$${kpis.costoDirectoPorLitro.toStringAsFixed(3)}/L) con un margen de +\$${margenLitro.toStringAsFixed(3)}/L.'
                        : '⚠️ Alerta de margen: tu costo directo (\$${kpis.costoDirectoPorLitro.toStringAsFixed(3)}/L) supera el precio de referencia (\$${precioRefLeche.toStringAsFixed(2)}/L). Revisa los gastos directos.'),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: kpis.totalLitrosProducidos == 0
                      ? AgroColors.textMuted
                      : (esRentableLeche
                          ? AgroColors.successText
                          : AgroColors.warningText),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Distribución de Egresos por Categoría
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AgroColors.borderMedium, width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '📂 Distribución de Egresos Directos',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 10),
              if (catsOrdenadas.isEmpty)
                const Text(
                  'Aún no hay egresos registrados. Usa la pestaña "Registrar" para cargar alimentación, sanidad, mano de obra o mantenimiento.',
                  style: TextStyle(color: AgroColors.textMuted, fontSize: 13.5),
                )
              else
                ...catsOrdenadas.map((entry) {
                  final pct = kpis.totalEgresos > 0
                      ? (entry.value / kpis.totalEgresos).clamp(0.0, 1.0)
                      : 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                entry.key,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color: AgroColors.textMain,
                                ),
                              ),
                            ),
                            Text(
                              '\$${entry.value.toStringAsFixed(2)} (${(pct * 100).toStringAsFixed(0)}%)',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: AgroColors.dangerText,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 8,
                            backgroundColor: AgroColors.bgApp,
                            color: AgroColors.primary,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: () => setState(() => _tabIndex = 1),
          icon: const Icon(Icons.add_card_rounded),
          label: const Text('Registrar Gasto o Ingreso en Caja'),
        ),
      ],
    );
  }

  Widget _buildTabRegistrar() {
    final categorias = _tipoMovimiento == 'Ingreso'
        ? TransaccionFinancieraItem.categoriasIngreso
        : TransaccionFinancieraItem.categoriasEgreso;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AgroColors.borderMedium, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Nuevo Asiento Operativo de Caja',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _TipoToggleCard(
                  label: '🧾 Egreso (Costo)',
                  activo: _tipoMovimiento == 'Egreso',
                  colorActivo: AgroColors.dangerText,
                  onTap: () => _cambiarTipoMovimiento('Egreso'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TipoToggleCard(
                  label: '💵 Ingreso',
                  activo: _tipoMovimiento == 'Ingreso',
                  colorActivo: AgroColors.primary,
                  onTap: () => _cambiarTipoMovimiento('Ingreso'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: categorias.contains(_categoria)
                ? _categoria
                : categorias.first,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Categoría Contable Operativa',
            ),
            items: categorias
                .map(
                  (c) => DropdownMenuItem<String>(
                    value: c,
                    child: Text(c, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _categoria = v);
            },
          ),
          const SizedBox(height: 12),

          // Calculadora auxiliar opcional Cantidad x Precio Unitario
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cantidadCtrl,
                  onChanged: (_) => _recalcularMontoDesdeUnitario(),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Cant. (Opcional)',
                    hintText: 'Ej. 10 sacos',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _precioUnitCtrl,
                  onChanged: (_) => _recalcularMontoDesdeUnitario(),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Precio Unit. (\$)',
                    hintText: 'Ej. 18.50',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _montoCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Monto Total (\$ USD) *',
              hintText: 'Ej. 185.00',
              prefixIcon: Icon(Icons.attach_money_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _fechaCtrl,
            decoration: InputDecoration(
              labelText: 'Fecha del Movimiento (AAAA-MM-DD)',
              suffixIcon: IconButton(
                icon: const Icon(Icons.calendar_today_rounded),
                onPressed: _elegirFecha,
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Concepto / Descripción *',
              hintText:
                  'Ej. Compra de 10 sacos de alimento concentrado y sal mineral',
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: _guardando ? null : _guardarMovimiento,
            icon: _guardando
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_rounded),
            label: Text(
              _tipoMovimiento == 'Egreso'
                  ? 'Registrar Egreso en Caja'
                  : 'Registrar Ingreso en Caja',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabLibro(List<TransaccionFinancieraItem> libro) {
    final filtrados = _filtroTipoLibro == 'TODOS'
        ? libro
        : libro.where((t) => t.tipoMovimiento == _filtroTipoLibro).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: Text('Todos (${libro.length})'),
              selected: _filtroTipoLibro == 'TODOS',
              onSelected: (_) => setState(() => _filtroTipoLibro = 'TODOS'),
            ),
            ChoiceChip(
              label: const Text('💵 Ingresos'),
              selected: _filtroTipoLibro == 'Ingreso',
              onSelected: (_) => setState(() => _filtroTipoLibro = 'Ingreso'),
            ),
            ChoiceChip(
              label: const Text('🧾 Egresos'),
              selected: _filtroTipoLibro == 'Egreso',
              onSelected: (_) => setState(() => _filtroTipoLibro = 'Egreso'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtrados.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AgroColors.borderSubtle),
            ),
            child: const Text(
              'No hay movimientos financieros que coincidan con este filtro.',
              style: TextStyle(color: AgroColors.textMuted),
            ),
          )
        else
          ...filtrados.map((tx) {
            final esIng = tx.esIngreso;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: esIng
                      ? AgroColors.successBorder
                      : AgroColors.dangerBorder,
                  width: 1.4,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${esIng ? "💵" : "🧾"} ${tx.categoria}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.textMain,
                          ),
                        ),
                      ),
                      Text(
                        '${esIng ? "+" : "-"}\$${tx.monto.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: esIng
                              ? AgroColors.successText
                              : AgroColors.dangerText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    tx.descripcion,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AgroColors.textMain,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      Text(
                        '📅 ${tx.fechaTransaccion}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AgroColors.textMuted,
                        ),
                      ),
                      if (tx.nombreUsuario != null &&
                          tx.nombreUsuario!.isNotEmpty)
                        Text(
                          '👤 ${tx.nombreUsuario}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AgroColors.textMuted,
                          ),
                        ),
                      if (tx.pendienteSync)
                        const Text(
                          '⏳ Cola Local FIFO',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.warningText,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

class _FinTabPill extends StatelessWidget {
  final String label;
  final bool activo;
  final VoidCallback onTap;

  const _FinTabPill({
    required this.label,
    required this.activo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: activo ? AgroColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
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
      ),
    );
  }
}

class _FinKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String meta;
  final Color bg;
  final Color border;
  final Color valueColor;

  const _FinKpiCard({
    required this.label,
    required this.value,
    required this.meta,
    required this.bg,
    required this.border,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.2,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            meta,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.8,
              fontWeight: FontWeight.w600,
              color: AgroColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _TipoToggleCard extends StatelessWidget {
  final String label;
  final bool activo;
  final Color colorActivo;
  final VoidCallback onTap;

  const _TipoToggleCard({
    required this.label,
    required this.activo,
    required this.colorActivo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: activo ? colorActivo : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: activo ? colorActivo : AgroColors.borderMedium,
            width: 1.6,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: activo ? Colors.white : AgroColors.textMain,
          ),
        ),
      ),
    );
  }
}
