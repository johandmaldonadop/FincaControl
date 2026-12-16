import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

class OrdenoTanqueScreen extends StatefulWidget {
  final AppViewModel vm;
  const OrdenoTanqueScreen({super.key, required this.vm});

  @override
  State<OrdenoTanqueScreen> createState() => _OrdenoTanqueScreenState();
}

class _OrdenoTanqueScreenState extends State<OrdenoTanqueScreen> {
  // 0: Individual | 1: Planilla Lote | 2: Historial (o Despacho en Admin) | 3: Historial (Admin)
  int _tabActiva = 0;

  String? _numVacaSel;
  bool _mostrarTodasHembras = false;
  String _jornada = 'Mañana';
  final _litrosIndivCtrl = TextEditingController();
  final Map<String, TextEditingController> _loteCtrls = {};

  // Despacho Comercial (Solo Admin)
  final _litrosVentaCtrl = TextEditingController();
  late final TextEditingController _precioLecheCtrl;
  final _compradorCtrl = TextEditingController();
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _precioLecheCtrl = TextEditingController(
      text: widget.vm.configuracion.precioRefLeche.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _litrosIndivCtrl.dispose();
    for (final c in _loteCtrls.values) {
      c.dispose();
    }
    _litrosVentaCtrl.dispose();
    _precioLecheCtrl.dispose();
    _compradorCtrl.dispose();
    super.dispose();
  }

  TextEditingController _ctrlLotePara(String numero) {
    return _loteCtrls.putIfAbsent(numero, () => TextEditingController());
  }

  Future<bool> _confirmarRangoInusual(double litros) async {
    if (litros >= 0.5 && litros <= 40.0) return true;
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('⚠️ Verificar Cantidad en Jornada'),
        content: Text(
          'Ingresaste ${litros.toStringAsFixed(1)} L para una sola jornada (rango habitual: 0.5 L a 40.0 L). ¿Confirmas que el dato es correcto?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Corregir'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, Confirmar'),
          ),
        ],
      ),
    );
    return res == true;
  }

  Future<void> _guardarOrdenoIndividual(AnimalCache vaca) async {
    final litros = double.tryParse(_litrosIndivCtrl.text.trim()) ?? 0.0;
    if (litros <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠️ Ingresa una cantidad mayor a 0 L.')),
      );
      return;
    }

    if (!await _confirmarRangoInusual(litros)) return;

    setState(() => _guardando = true);
    try {
      final (item, enNube) = await widget.vm.registrarOrdenoIndividual(
        animal: vaca,
        jornada: _jornada,
        cantidadLitros: litros,
      );
      _litrosIndivCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              item.esDescarte
                  ? '🚨 ALERTA SANITARIA: ${litros.toStringAsFixed(1)} L registrados como DESCARTE (no sumados al tanque).'
                  : (enNube
                      ? '✅ +${litros.toStringAsFixed(1)} L sumados al tanque y sincronizados.'
                      : '📱 +${litros.toStringAsFixed(1)} L sumados al tanque local (se subirá al detectar red).'),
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

  Future<void> _guardarPlanillaLote(List<AnimalCache> vacasParidas) async {
    final mapa = <AnimalCache, double>{};
    for (final v in vacasParidas) {
      final val =
          double.tryParse(_ctrlLotePara(v.numeroIdentificador).text.trim()) ??
              0.0;
      if (val > 0) {
        mapa[v] = val;
      }
    }

    if (mapa.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Digita los litros de al menos una vaca.'),
        ),
      );
      return;
    }

    setState(() => _guardando = true);
    try {
      final (proc, aptos, descarte, enNube) =
          await widget.vm.registrarOrdenoPorLote(
        litrosPorVaca: mapa,
        jornada: _jornada,
      );
      for (final c in _loteCtrls.values) {
        c.clear();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${enNube ? "✅" : "📱"} Lote $_jornada ($proc vacas): +${aptos.toStringAsFixed(1)} L al tanque${descarte > 0 ? " | 🚨 ${descarte.toStringAsFixed(1)} L a descarte" : ""}.',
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

  Future<void> _despacharTanque() async {
    final litros = double.tryParse(_litrosVentaCtrl.text.trim()) ?? 0.0;
    final precio = double.tryParse(_precioLecheCtrl.text.trim()) ?? 0.0;
    final destino = _compradorCtrl.text.trim();

    if (litros <= 0 || precio <= 0 || destino.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '⚠️ Completa litros a despachar, precio unitario y comprador/receptora.',
          ),
        ),
      );
      return;
    }

    setState(() => _guardando = true);
    try {
      final hoyIso = DateTime.now().toIso8601String().substring(0, 10);
      final (venta, enNube) = await widget.vm.despacharVentaLeche(
        fechaDespachoIso: hoyIso,
        litrosVendidos: litros,
        precioUnitarioLitro: precio,
        compradorDestino: destino,
      );
      _litrosVentaCtrl.clear();
      _compradorCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enNube
                  ? '✅ Despacho registrado: -${venta.litrosVendidos.toStringAsFixed(1)} L del tanque (+\$${venta.montoTotal.toStringAsFixed(2)} USD).'
                  : '📱 Despacho guardado en local: -${venta.litrosVendidos.toStringAsFixed(1)} L del tanque (+\$${venta.montoTotal.toStringAsFixed(2)} USD).',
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
    final esAdmin = vm.esAdmin;
    final todos = vm.repo.listaPadronMemoria;
    final vacasParidas = todos
        .where((a) => a.condicionFisiologica.toLowerCase().contains('parida'))
        .toList();
    final hembrasAdultas = todos
        .where(
          (a) =>
              a.sexo == 'Hembra' &&
              ReglasZootecnicas.admitePrenez(a.sexo, a.condicionFisiologica),
        )
        .toList();

    final stock = vm.litrosDisponiblesTanque;
    final cap = vm.configuracion.capacidadTanqueLitros <= 0
        ? 2000.0
        : vm.configuracion.capacidadTanqueLitros;
    final pctLlenado = (stock / cap).clamp(0.0, 1.0);

    final hoyPrefijo = DateTime.now().toIso8601String().substring(0, 10);
    double aptosHoy = 0.0;
    double descarteHoy = 0.0;
    for (final o in vm.historialOrdenos) {
      if (o.fechaHora.startsWith(hoyPrefijo)) {
        if (o.esDescarte) {
          descarteHoy += o.cantidadLitros;
        } else {
          aptosHoy += o.cantidadLitros;
        }
      }
    }
    final promedioVaca =
        vacasParidas.isEmpty ? 0.0 : (aptosHoy / vacasParidas.length);

    return RefreshIndicator(
      onRefresh: vm.refrescarVistaActual,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
        children: [
          const Text(
            '🥛 Control de Ordeño y Tanque de Leche',
            style: TextStyle(
              fontSize: 18.5,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 12),

          // Tarjeta Superior del Tanque de Enfriamiento
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AgroColors.tankBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AgroColors.tankBorder, width: 1.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Flexible(
                      child: Text(
                        '❄️ TANQUE DE ENFRIAMIENTO (LECHE APTA)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AgroColors.tankText,
                        ),
                      ),
                    ),
                    Text(
                      '${(pctLlenado * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: AgroColors.tankText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${stock.toStringAsFixed(1)} L / ${cap.toStringAsFixed(0)} L',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: AgroColors.tankText,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: pctLlenado,
                    minHeight: 10,
                    backgroundColor: Colors.white,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AgroColors.tankText,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      '🟢 Hoy al tanque: ${aptosHoy.toStringAsFixed(1)} L',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AgroColors.textMain,
                      ),
                    ),
                    Text(
                      '🚨 Descarte hoy: ${descarteHoy.toStringAsFixed(1)} L',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AgroColors.dangerText,
                      ),
                    ),
                    Text(
                      '📊 Promedio: ${promedioVaca.toStringAsFixed(1)} L/vaca',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AgroColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Pestañas internas según rol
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
                  child: _TabPillOrdeno(
                    label: '🥛 Indiv.',
                    activo: _tabActiva == 0,
                    onTap: () => setState(() => _tabActiva = 0),
                  ),
                ),
                Expanded(
                  child: _TabPillOrdeno(
                    label: '📋 Lote (${vacasParidas.length})',
                    activo: _tabActiva == 1,
                    onTap: () => setState(() => _tabActiva = 1),
                  ),
                ),
                if (esAdmin)
                  Expanded(
                    child: _TabPillOrdeno(
                      label: '🚚 Despacho',
                      activo: _tabActiva == 2,
                      onTap: () => setState(() => _tabActiva = 2),
                    ),
                  ),
                Expanded(
                  child: _TabPillOrdeno(
                    label: '📜 Historial',
                    activo: _tabActiva == (esAdmin ? 3 : 2),
                    onTap: () =>
                        setState(() => _tabActiva = esAdmin ? 3 : 2),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          if (_tabActiva == 0)
            _construirOrdenoIndividual(
              _mostrarTodasHembras ? hembrasAdultas : vacasParidas,
              hembrasAdultas,
            ),
          if (_tabActiva == 1) _construirPlanillaLote(vacasParidas),
          if (esAdmin && _tabActiva == 2)
            _construirDespachoTanque(stock, vm.historialVentasLeche),
          if (_tabActiva == (esAdmin ? 3 : 2))
            _construirHistorialOrdenos(vm.historialOrdenos),
        ],
      ),
    );
  }

  Widget _construirSelectorJornada() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor:
                  _jornada == 'Mañana' ? AgroColors.primaryLight : Colors.white,
              side: BorderSide(
                color: _jornada == 'Mañana'
                    ? AgroColors.primary
                    : AgroColors.borderMedium,
                width: _jornada == 'Mañana' ? 2 : 1.2,
              ),
            ),
            onPressed: () => setState(() => _jornada = 'Mañana'),
            child: const Text('🌅 Mañana'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor:
                  _jornada == 'Tarde' ? AgroColors.primaryLight : Colors.white,
              side: BorderSide(
                color: _jornada == 'Tarde'
                    ? AgroColors.primary
                    : AgroColors.borderMedium,
                width: _jornada == 'Tarde' ? 2 : 1.2,
              ),
            ),
            onPressed: () => setState(() => _jornada = 'Tarde'),
            child: const Text('🌇 Tarde'),
          ),
        ),
      ],
    );
  }

  Widget _construirOrdenoIndividual(
    List<AnimalCache> listaMostrada,
    List<AnimalCache> todasHembras,
  ) {
    final fuente = listaMostrada.isNotEmpty ? listaMostrada : todasHembras;
    if (fuente.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AgroColors.borderSubtle),
        ),
        child: const Text(
          '⚠️ No hay vacas registradas en el censo activo para ordeñar.',
          style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
        ),
      );
    }

    final vacaActual = fuente.firstWhere(
      (a) => a.numeroIdentificador == _numVacaSel,
      orElse: () => fuente.first,
    );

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
          _construirSelectorJornada(),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            key: ValueKey('ord_ind_${vacaActual.numeroIdentificador}_${fuente.length}'),
            initialValue: vacaActual.numeroIdentificador,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Vaca en Ordeño (#N° ID) *',
            ),
            items: fuente
                .map(
                  (a) => DropdownMenuItem(
                    value: a.numeroIdentificador,
                    child: Text(
                      '#${a.numeroIdentificador} ${a.nombreAlias}${a.enRetiroLeche ? " 🚨 (EN RETIRO)" : ""}',
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _numVacaSel = v);
            },
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(
                () => _mostrarTodasHembras = !_mostrarTodasHembras,
              ),
              child: Text(
                _mostrarTodasHembras
                    ? 'Filtrar solo Vacas Paridas'
                    : 'Mostrar también novillas/otras hembras',
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ),

          // Banner rojo obligatorio de inocuidad si la vaca tiene retiro de leche activo
          if (vacaActual.enRetiroLeche) ...[
            Container(
              padding: const EdgeInsets.all(13),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AgroColors.dangerBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AgroColors.dangerBorder, width: 2),
              ),
              child: Text(
                '⚠️ VACA BAJO TRATAMIENTO: NO MEZCLAR LECHE EN TANQUE.\nRetiro vigente hasta ${vacaActual.retiroLecheHasta}. Los litros se guardarán automáticamente como DESCARTE.',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.dangerText,
                ),
              ),
            ),
          ],

          TextField(
            controller: _litrosIndivCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Litros Ordeñados (L) *',
              hintText: 'Ej: 12.5',
              prefixIcon: Icon(Icons.water_drop_outlined),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            style: vacaActual.enRetiroLeche
                ? ElevatedButton.styleFrom(
                    backgroundColor: AgroColors.dangerText,
                  )
                : null,
            onPressed:
                _guardando ? null : () => _guardarOrdenoIndividual(vacaActual),
            child: Text(
              _guardando
                  ? 'Guardando...'
                  : (vacaActual.enRetiroLeche
                      ? '🚨 Registrar como Leche de Descarte'
                      : '🥛 Registrar y Sumar al Tanque'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirPlanillaLote(List<AnimalCache> vacasParidas) {
    if (vacasParidas.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AgroColors.borderSubtle),
        ),
        child: const Text(
          'No hay hembras con condición "Vaca parida" activas en el censo.',
          style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AgroColors.primaryBorder, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '📋 Planilla Rápida de Vaquera (Vacas Paridas)',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 10),
          _construirSelectorJornada(),
          const SizedBox(height: 12),
          ...vacasParidas.map(
            (v) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: v.enRetiroLeche ? AgroColors.dangerBg : AgroColors.bgApp,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: v.enRetiroLeche
                      ? AgroColors.dangerBorder
                      : AgroColors.borderSubtle,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '#${v.numeroIdentificador} ${v.nombreAlias}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.textMain,
                          ),
                        ),
                        Text(
                          v.enRetiroLeche
                              ? '🚨 Retiro (Irá a Descarte)'
                              : '🟢 Apta para Tanque',
                          style: TextStyle(
                            fontSize: 11.8,
                            fontWeight: FontWeight.w700,
                            color: v.enRetiroLeche
                                ? AgroColors.dangerText
                                : AgroColors.successText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 105,
                    child: TextField(
                      controller: _ctrlLotePara(v.numeroIdentificador),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      textAlign: TextAlign.right,
                      decoration: const InputDecoration(
                        hintText: '0.0',
                        suffixText: 'L',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed:
                _guardando ? null : () => _guardarPlanillaLote(vacasParidas),
            child: Text(
              _guardando
                  ? 'Procesando lote...'
                  : '💾 Guardar Planilla Completa',
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirDespachoTanque(
    double stockDisponible,
    List<VentaLecheRegistro> ventas,
  ) {
    final l = double.tryParse(_litrosVentaCtrl.text.trim()) ?? 0.0;
    final p = double.tryParse(_precioLecheCtrl.text.trim()) ?? 0.0;
    final total = l * p;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AgroColors.tankBorder, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '🚚 Despacho Comercial del Tanque',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Disponible para venta: ${stockDisponible.toStringAsFixed(1)} L',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AgroColors.tankText,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _litrosVentaCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Litros a Vender *',
                        suffixIcon: TextButton(
                          onPressed: () => setState(() {
                            _litrosVentaCtrl.text =
                                stockDisponible.toStringAsFixed(1);
                          }),
                          child: const Text('Máx'),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _precioLecheCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Precio (\$/L) *',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _compradorCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Receptora / Quesera / Comprador *',
                  hintText: 'Ej: Lácteos Perijá',
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AgroColors.successBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Total Ingreso a Caja: \$ ${total.toStringAsFixed(2)} USD',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AgroColors.successText,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: _guardando ? null : _despacharTanque,
                child: Text(
                  _guardando
                      ? 'Procesando...'
                      : '🚚 Confirmar Despacho y Descontar Tanque',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          '📋 Últimos Despachos de Leche',
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: AgroColors.textMain,
          ),
        ),
        const SizedBox(height: 8),
        if (ventas.isEmpty)
          const Text(
            'Aún no se han registrado ventas de leche.',
            style: TextStyle(color: AgroColors.textMuted),
          )
        else
          ...ventas.map(
            (v) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AgroColors.borderSubtle),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${v.compradorDestino} • ${v.litrosVendidos.toStringAsFixed(1)} L',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.textMain,
                          ),
                        ),
                        Text(
                          '${v.fechaDespacho} (\$${v.precioUnitarioLitro.toStringAsFixed(2)}/L)',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AgroColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '+\$${v.montoTotal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AgroColors.successText,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _construirHistorialOrdenos(List<RegistroOrdenoItem> ordenos) {
    if (ordenos.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AgroColors.borderSubtle),
        ),
        child: const Text(
          'Aún no se han registrado ordeños.',
          style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
        ),
      );
    }

    return Column(
      children: ordenos
          .map(
            (o) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: o.esDescarte ? AgroColors.dangerBg : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: o.esDescarte
                      ? AgroColors.dangerBorder
                      : AgroColors.borderSubtle,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '#${o.numeroIdentificador} ${o.nombreAlias} • ${o.jornada}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.textMain,
                          ),
                        ),
                        Text(
                          '${o.fechaHora.length >= 10 ? o.fechaHora.substring(0, 10) : o.fechaHora} • ${o.esDescarte ? "🚨 Descarte por Retiro" : "🟢 Sumado al Tanque"}',
                          style: TextStyle(
                            fontSize: 12.2,
                            fontWeight: FontWeight.w600,
                            color: o.esDescarte
                                ? AgroColors.dangerText
                                : AgroColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${o.cantidadLitros.toStringAsFixed(1)} L',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: o.esDescarte
                          ? AgroColors.dangerText
                          : AgroColors.tankText,
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}

class _TabPillOrdeno extends StatelessWidget {
  final String label;
  final bool activo;
  final VoidCallback onTap;

  const _TabPillOrdeno({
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
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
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
            fontSize: 12.2,
            fontWeight: FontWeight.w800,
            color: activo ? Colors.white : AgroColors.textMuted,
          ),
        ),
      ),
    );
  }
}
