import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';
import 'hoja_vida_sheet.dart';

class GanadoCensoScreen extends StatefulWidget {
  final AppViewModel vm;
  const GanadoCensoScreen({super.key, required this.vm});

  @override
  State<GanadoCensoScreen> createState() => _GanadoCensoScreenState();
}

class _GanadoCensoScreenState extends State<GanadoCensoScreen> {
  // 0: Padrón Activo | 1: Registrar Animal (Admin) | 2: Historial Canal (Admin)
  int _tabActiva = 0;
  final _searchCtrl = TextEditingController();

  // Controles del formulario de Alta Manual (Exclusivo Admin)
  final _numIdCtrl = TextEditingController();
  final _nombreCtrl = TextEditingController();
  late final TextEditingController _hierroCtrl;
  final _pesoCtrl = TextEditingController();
  final _madreCtrl = TextEditingController();
  final _padreCtrl = TextEditingController();

  String _sexo = 'Hembra';
  String _condicion = 'Vaca parida';
  String _proposito = 'Doble Propósito';
  bool _estaPrenada = false;
  String? _idRazaSeleccionada;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _hierroCtrl =
        TextEditingController(text: widget.vm.configuracion.hierroOficial);
    _proposito = ['Doble Propósito', 'Leche', 'Carne']
            .contains(widget.vm.configuracion.propositoPrincipal)
        ? widget.vm.configuracion.propositoPrincipal
        : 'Doble Propósito';
    if (widget.vm.razas.isNotEmpty) {
      _idRazaSeleccionada = widget.vm.razas.first.idRaza;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _numIdCtrl.dispose();
    _nombreCtrl.dispose();
    _hierroCtrl.dispose();
    _pesoCtrl.dispose();
    _madreCtrl.dispose();
    _padreCtrl.dispose();
    super.dispose();
  }

  void _cambiarSexo(String nuevoSexo) {
    final lista = ReglasZootecnicas.condicionesPorSexo(nuevoSexo);
    final nuevaCondicion = lista.first;
    setState(() {
      _sexo = nuevoSexo;
      _condicion = nuevaCondicion;
      _estaPrenada = ReglasZootecnicas.normalizarPrenez(
        sexo: nuevoSexo,
        condicion: nuevaCondicion,
        valorSolicitado: false,
      );
    });
  }

  void _cambiarCondicion(String nuevaCondicion) {
    setState(() {
      _condicion = nuevaCondicion;
      _estaPrenada = ReglasZootecnicas.normalizarPrenez(
        sexo: _sexo,
        condicion: nuevaCondicion,
        valorSolicitado: _estaPrenada,
      );
    });
  }

  Future<void> _dialogoNuevaRazaEnSitio() async {
    final ctrl = TextEditingController();
    final nombre = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🧬 Nueva Raza Personalizada'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nombre de la Raza o Cruce *',
            hintText: 'Ej: Girolando 5/8, Carora Pura...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (nombre != null && nombre.isNotEmpty) {
      try {
        await widget.vm.agregarNuevaRaza(nombre);
        final creada = widget.vm.razas.where(
          (r) => r.nombreRaza.toLowerCase() == nombre.toLowerCase(),
        );
        if (mounted) {
          setState(() {
            if (creada.isNotEmpty) {
              _idRazaSeleccionada = creada.first.idRaza;
            }
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('✅ Raza "$nombre" lista y seleccionada.')),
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

  Future<void> _guardarAnimal() async {
    final numClean = _numIdCtrl.text.trim().replaceAll('#', '');
    final alias = _nombreCtrl.text.trim();
    final peso = double.tryParse(_pesoCtrl.text.trim()) ?? 0.0;
    final razas = widget.vm.razas;

    if (numClean.isEmpty || peso <= 0 || razas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '⚠️ Indica el N° Identificador y un Peso válido (> 0 kg).',
          ),
        ),
      );
      return;
    }

    final razaObj = razas.firstWhere(
      (r) => r.idRaza == _idRazaSeleccionada,
      orElse: () => razas.first,
    );

    setState(() => _guardando = true);
    try {
      final (creado, enNube) = await widget.vm.registrarAnimalCenso(
        numeroIdentificador: numClean,
        hierro: _hierroCtrl.text.trim(),
        nombreAlias: alias,
        sexo: _sexo,
        raza: razaObj,
        proposito: _proposito,
        condicionFisiologica: _condicion,
        estaPrenada: _estaPrenada,
        numeroMadre: _madreCtrl.text.trim(),
        numeroPadre: _padreCtrl.text.trim(),
        pesoActualKg: peso,
      );

      _numIdCtrl.clear();
      _nombreCtrl.clear();
      _pesoCtrl.clear();
      _madreCtrl.clear();
      _padreCtrl.clear();

      if (mounted) {
        setState(() => _tabActiva = 0);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enNube
                  ? '✅ #${creado.numeroIdentificador} (${creado.nombreAlias}) incorporado y sincronizado en SQLite Cloud.'
                  : '📱 #${creado.numeroIdentificador} (${creado.nombreAlias}) guardado en el censo local. Se subirá al detectar internet.',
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
    final ventasCanal = vm.historialVentasCanal;

    return LayoutBuilder(
      builder: (context, constraints) {
        final esAncha = constraints.maxWidth >= 700;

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
                          '🐄 Censo e Inventario Bovino',
                          style: TextStyle(
                            fontSize: 18.5,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.textMain,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Padrón activo, etapas fisiológicas y trazabilidad genealógica',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AgroColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!esAdmin)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AgroColors.primaryLight,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Text(
                        'Consulta de Campo',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AgroColors.primaryDark,
                        ),
                      ),
                    ),
                ],
              ),

              if (esAdmin) ...[
                const SizedBox(height: 14),
                // Selector limpio de sub-vistas separadas (evita sobrecarga visual)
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
                        child: _SubTabBtn(
                          label: '📋 Padrón (${todos.length})',
                          activo: _tabActiva == 0,
                          onTap: () => setState(() => _tabActiva = 0),
                        ),
                      ),
                      Expanded(
                        child: _SubTabBtn(
                          label: '➕ Registrar',
                          activo: _tabActiva == 1,
                          onTap: () => setState(() => _tabActiva = 1),
                        ),
                      ),
                      Expanded(
                        child: _SubTabBtn(
                          label: '🥩 Canal (${ventasCanal.length})',
                          activo: _tabActiva == 2,
                          onTap: () => setState(() => _tabActiva = 2),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),

              if (!esAdmin || _tabActiva == 0)
                _construirVistaPadron(vm, todos, esAncha, esAdmin),
              if (esAdmin && _tabActiva == 1) _construirFormularioAlta(vm),
              if (esAdmin && _tabActiva == 2)
                _construirVistaHistorialCanal(ventasCanal),
            ],
          ),
        );
      },
    );
  }

  Widget _construirVistaPadron(
    AppViewModel vm,
    List<AnimalCache> todos,
    bool esAncha,
    bool esAdmin,
  ) {
    final filtrados = vm.resultadosCenso;
    final paridas = todos
        .where((a) => a.condicionFisiologica.toLowerCase().contains('parida'))
        .length;
    final prenadas = todos.where((a) => a.estaPrenada).length;
    final machosOCeba =
        todos.where((a) => a.sexo == 'Macho' || a.esCriaOLevante).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Resumen rápido 2x2 / 4 col
        GridView.count(
          crossAxisCount: esAncha ? 4 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: esAncha ? 1.9 : 1.75,
          children: [
            _CensoKpi('🐄 Activos', '${todos.length}'),
            _CensoKpi(
              '🥛 Vacas Paridas',
              '$paridas',
              color: AgroColors.tankText,
            ),
            _CensoKpi(
              '🤰 Preñadas',
              '$prenadas',
              color: AgroColors.successText,
            ),
            _CensoKpi('🐂 Machos / Crías', '$machosOCeba'),
          ],
        ),

        const SizedBox(height: 14),

        // Buscador O(1) + Filtros por etapa
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AgroColors.primaryBorder, width: 1.6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _searchCtrl,
                onChanged: vm.actualizarBusquedaCenso,
                decoration: InputDecoration(
                  hintText: 'Buscar por #N° ID, nombre, hierro o raza...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: vm.busquedaCenso.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchCtrl.clear();
                            vm.actualizarBusquedaCenso('');
                          },
                          icon: const Icon(Icons.clear),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _ChipFiltroCenso(
                    label: 'Todos',
                    activo: vm.filtroChipCenso == 'TODAS',
                    onTap: () {
                      _searchCtrl.clear();
                      vm.seleccionarChipCenso('TODAS');
                    },
                  ),
                  _ChipFiltroCenso(
                    label: '🥛 Paridas',
                    activo: vm.filtroChipCenso == 'PARIDAS',
                    onTap: () => vm.seleccionarChipCenso('PARIDAS'),
                  ),
                  _ChipFiltroCenso(
                    label: '🤰 Preñadas',
                    activo: vm.filtroChipCenso == 'PRENADAS',
                    onTap: () => vm.seleccionarChipCenso('PRENADAS'),
                  ),
                  _ChipFiltroCenso(
                    label: '🐂 Machos',
                    activo: vm.filtroChipCenso == 'MACHOS',
                    onTap: () => vm.seleccionarChipCenso('MACHOS'),
                  ),
                  _ChipFiltroCenso(
                    label: '🐮 Crías / Levante',
                    activo: vm.filtroChipCenso == 'CRIAS_LEVANTE',
                    onTap: () => vm.seleccionarChipCenso('CRIAS_LEVANTE'),
                  ),
                  _ChipFiltroCenso(
                    label: '⛔ En Retiro',
                    activo: vm.filtroChipCenso == 'RETIRO',
                    esAlerta: true,
                    onTap: () => vm.seleccionarChipCenso('RETIRO'),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        if (todos.isEmpty)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AgroColors.borderSubtle),
            ),
            child: Column(
              children: [
                const Text('🐄', style: TextStyle(fontSize: 38)),
                const SizedBox(height: 8),
                const Text(
                  'Aún no hay animales registrados en el censo activo',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AgroColors.textMain,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  esAdmin
                      ? 'Registra las primeras reses de tu finca para habilitar ordeños, pesajes y trazabilidad.'
                      : 'Solicita al Administrador cargar el padrón inicial o sincroniza la red.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AgroColors.textMuted,
                  ),
                ),
                if (esAdmin) ...[
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () => setState(() => _tabActiva = 1),
                    icon: const Icon(Icons.add),
                    label: const Text('Registrar Primer Animal'),
                  ),
                ],
              ],
            ),
          )
        else if (filtrados.isEmpty)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AgroColors.borderSubtle),
            ),
            child: const Text(
              '🔍 Ningún ejemplar coincide con el filtro actual.',
              style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
            ),
          )
        else
          ...filtrados.map(
            (a) => _TarjetaAnimalCenso(
              animal: a,
              onTap: () => mostrarHojaVidaAnimal(context, vm, a),
            ),
          ),
      ],
    );
  }

  Widget _construirFormularioAlta(AppViewModel vm) {
    final condiciones = ReglasZootecnicas.condicionesPorSexo(_sexo);
    final admitePrenez = ReglasZootecnicas.admitePrenez(_sexo, _condicion);
    final prenezFija = ReglasZootecnicas.prenezObligatoria(_sexo, _condicion);
    final razas = vm.razas;
    final idRazaValida =
        razas.any((r) => r.idRaza == _idRazaSeleccionada)
            ? _idRazaSeleccionada
            : (razas.isNotEmpty ? razas.first.idRaza : null);

    final posiblesMadres = vm.repo.listaPadronMemoria
        .where(
          (a) =>
              a.sexo == 'Hembra' &&
              ReglasZootecnicas.admitePrenez(a.sexo, a.condicionFisiologica),
        )
        .take(8)
        .toList();
    final posiblesPadres = vm.repo.listaPadronMemoria
        .where((a) => a.sexo == 'Macho')
        .take(8)
        .toList();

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
          const Text(
            '➕ Incorporar Animal al Censo Activo',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 14),

          // 1. N° Identificador + Nombre/Alias
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _numIdCtrl,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'N° ID / Arete *',
                    hintText: 'Ej: 042',
                    prefixText: '#',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _nombreCtrl,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Nombre o Alias (Opcional)',
                    hintText: 'Ej: Mariposa (puedes dejarlo vacío)',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. Hierro de propiedad y procedencia (con micro-tooltip ℹ️)
          TextField(
            controller: _hierroCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Hierro (Propietario / Procedencia) *',
              helperText:
                  'Iniciales o figura de propiedad (distinto al N° individual)',
              suffixIcon: Tooltip(
                message:
                    'En Venezuela varios animales comparten el mismo Hierro de propiedad, mientras que el N° Identificador es único por res activa.',
                triggerMode: TooltipTriggerMode.tap,
                child: Icon(Icons.info_outline, size: 20),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 3. Sexo (Conmutador ergonómico)
          const Text(
            'Sexo del Ejemplar *',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _SelectorSexoBtn(
                  label: '🐄 Hembra',
                  seleccionado: _sexo == 'Hembra',
                  onTap: () => _cambiarSexo('Hembra'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SelectorSexoBtn(
                  label: '🐂 Macho',
                  seleccionado: _sexo == 'Macho',
                  onTap: () => _cambiarSexo('Macho'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 4. Condición Fisiológica dinámica según Sexo
          DropdownButtonFormField<String>(
            key: ValueKey('cond_$_sexo'),
            initialValue:
                condiciones.contains(_condicion) ? _condicion : condiciones.first,
            decoration: const InputDecoration(
              labelText: 'Condición Fisiológica / Etapa *',
            ),
            items: condiciones
                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                .toList(),
            onChanged: (v) {
              if (v != null) _cambiarCondicion(v);
            },
          ),
          const SizedBox(height: 12),

          // 5. Estado de Preñez condicional
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: admitePrenez ? AgroColors.successBg : AgroColors.bgApp,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: admitePrenez
                    ? AgroColors.primaryBorder
                    : AgroColors.borderSubtle,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '🤰 ¿Está Preñada?',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AgroColors.textMain,
                        ),
                      ),
                      Text(
                        !admitePrenez
                            ? 'No aplica para machos ni becerras/mautas'
                            : (prenezFija
                                ? 'Sí (Implícito en $_condicion)'
                                : (_estaPrenada ? 'Sí (Gestante)' : 'No (Vacía)')),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AgroColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: admitePrenez && _estaPrenada,
                  onChanged: (!admitePrenez || prenezFija)
                      ? null
                      : (val) => setState(() => _estaPrenada = val),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 6. Raza + Botón integrado de Nueva Raza
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('raza_${razas.length}_$idRazaValida'),
                  initialValue: idRazaValida,
                  decoration: const InputDecoration(
                    labelText: 'Raza o Cruce *',
                  ),
                  items: razas
                      .map(
                        (r) => DropdownMenuItem(
                          value: r.idRaza,
                          child: Text(r.nombreRaza),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _idRazaSeleccionada = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 54,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(110, 54),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: _dialogoNuevaRazaEnSitio,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Raza'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 7. Propósito + Peso Actual
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<String>(
                  initialValue: _proposito,
                  decoration: const InputDecoration(
                    labelText: 'Propósito *',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Doble Propósito',
                      child: Text('Doble Propósito'),
                    ),
                    DropdownMenuItem(value: 'Leche', child: Text('Leche')),
                    DropdownMenuItem(value: 'Carne', child: Text('Carne')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _proposito = v);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _pesoCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Peso (kg) *',
                    hintText: '420',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 8. Genealogía por N° Identificador (Opcional)
          const Text(
            '🧬 Genealogía por N° Identificador (Opcional)',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _madreCtrl,
                  decoration: const InputDecoration(
                    labelText: 'N° ID Madre',
                    hintText: 'Ej: 042',
                    prefixText: '#',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _padreCtrl,
                  decoration: const InputDecoration(
                    labelText: 'N° ID Padre / Toro',
                    hintText: 'Ej: 901',
                    prefixText: '#',
                  ),
                ),
              ),
            ],
          ),
          if (posiblesMadres.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: posiblesMadres
                  .map(
                    (m) => ActionChip(
                      label: Text(
                        '🐄 #${m.numeroIdentificador} ${m.nombreAlias}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      onPressed: () =>
                          setState(() => _madreCtrl.text = m.numeroIdentificador),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (posiblesPadres.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: posiblesPadres
                  .map(
                    (p) => ActionChip(
                      label: Text(
                        '🐂 #${p.numeroIdentificador} ${p.nombreAlias}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      onPressed: () =>
                          setState(() => _padreCtrl.text = p.numeroIdentificador),
                    ),
                  )
                  .toList(),
            ),
          ],

          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: _guardando ? null : _guardarAnimal,
            child: Text(
              _guardando
                  ? 'Guardando ejemplar...'
                  : '💾 Incorporar al Censo Activo',
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirVistaHistorialCanal(List<VentaCanalRegistro> ventas) {
    if (ventas.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AgroColors.borderSubtle),
        ),
        child: const Column(
          children: [
            Text('🥩', style: TextStyle(fontSize: 34)),
            SizedBox(height: 8),
            Text(
              'Sin ventas o beneficios en canal registrados',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AgroColors.textMain,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Para liquidar un ejemplar en canal y liberar su N° Identificador, abre su Hoja de Vida desde el Padrón Activo.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: AgroColors.textMuted),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: ventas
          .map(
            (v) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(15),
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
                          '🥩 ${v.nombreAlias} • Ex-N° #${v.idNumeroLiberado}',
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
                          color: AgroColors.successBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '🔓 #${v.idNumeroLiberado} Liberado',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.successText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Fecha: ${v.fechaBeneficio} • Destino: ${v.compradorMatadero}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AgroColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Peso Vivo: ${v.pesoVivoKg.toStringAsFixed(1)} kg → Canal: ${v.pesoCanalKg.toStringAsFixed(1)} kg (${v.rendimientoCanalPct.toStringAsFixed(0)}%) • Ingreso: \$${v.montoTotal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 13.2,
                      fontWeight: FontWeight.w700,
                      color: AgroColors.primaryDark,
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

class _SubTabBtn extends StatelessWidget {
  final String label;
  final bool activo;
  final VoidCallback onTap;

  const _SubTabBtn({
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

class _CensoKpi extends StatelessWidget {
  final String label;
  final String valor;
  final Color color;

  const _CensoKpi(
    this.label,
    this.valor, {
    this.color = AgroColors.textMain,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
            valor,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChipFiltroCenso extends StatelessWidget {
  final String label;
  final bool activo;
  final bool esAlerta;
  final VoidCallback onTap;

  const _ChipFiltroCenso({
    required this.label,
    required this.activo,
    this.esAlerta = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = activo
        ? (esAlerta ? AgroColors.dangerText : AgroColors.primary)
        : Colors.white;
    final fg = activo
        ? Colors.white
        : (esAlerta ? AgroColors.dangerText : AgroColors.textMuted);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: activo
                ? bg
                : (esAlerta
                    ? AgroColors.dangerBorder
                    : AgroColors.borderMedium),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.2,
            fontWeight: FontWeight.w800,
            color: fg,
          ),
        ),
      ),
    );
  }
}

class _SelectorSexoBtn extends StatelessWidget {
  final String label;
  final bool seleccionado;
  final VoidCallback onTap;

  const _SelectorSexoBtn({
    required this.label,
    required this.seleccionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: seleccionado ? AgroColors.primaryLight : AgroColors.bgApp,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: seleccionado ? AgroColors.primary : AgroColors.borderMedium,
            width: seleccionado ? 2 : 1.3,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: seleccionado ? AgroColors.primaryDark : AgroColors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _TarjetaAnimalCenso extends StatelessWidget {
  final AnimalCache animal;
  final VoidCallback onTap;

  const _TarjetaAnimalCenso({
    required this.animal,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final retiro = animal.tieneRetiroActivo;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: retiro ? const Color(0xFFFEF2F2) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color:
                    retiro ? AgroColors.dangerBorder : AgroColors.borderSubtle,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: retiro
                        ? const Color(0xFFFEE2E2)
                        : AgroColors.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '#${animal.numeroIdentificador}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: retiro
                          ? AgroColors.dangerText
                          : AgroColors.primaryDark,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              animal.nombreAlias,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: AgroColors.textMain,
                              ),
                            ),
                          ),
                          if (animal.estaPrenada) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AgroColors.successBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                '🤰 Preñada',
                                style: TextStyle(
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w800,
                                  color: AgroColors.successText,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${animal.condicionFisiologica} • ${animal.nombreRaza} • ${animal.ultimoPesoKg.toStringAsFixed(0)} kg',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.8,
                          color: AgroColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Hierro: ${animal.hierro}${animal.numeroMadre != null ? ' • Madre: #${animal.numeroMadre}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.8,
                          color: AgroColors.textDim,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      retiro ? '🚨 Retiro' : '🟢 Apta',
                      style: TextStyle(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w800,
                        color: retiro
                            ? AgroColors.dangerText
                            : AgroColors.successText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AgroColors.textDim,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
