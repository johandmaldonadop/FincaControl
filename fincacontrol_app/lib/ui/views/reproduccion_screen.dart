import 'package:material_ui/material_ui.dart';

import '../../data/services/api_service.dart';
import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';
import 'hoja_vida_sheet.dart';

class ReproduccionScreen extends StatefulWidget {
  final AppViewModel vm;
  const ReproduccionScreen({super.key, required this.vm});

  @override
  State<ReproduccionScreen> createState() => _ReproduccionScreenState();
}

class _ReproduccionScreenState extends State<ReproduccionScreen> {
  int _tabIndex = 0; // 0: Registrar, 1: Control Reproductivo, 2: Historial
  String _subFiltroControl =
      'GESTANTES'; // 'GESTANTES' | 'POR_PARIR_240' | 'VACAS_VACIAS' | 'NOVILLAS_VACIAS' | 'ESCOTERO'

  String _filtroHembra = '';
  bool _mostrarListaHembras = false;
  final _filtroHembraCtrl = TextEditingController();
  AnimalCache? _hembraSeleccionada;
  String _tipoEvento = 'Inseminación / Monta';
  String _tipoServicio = 'Monta Natural';
  AnimalCache? _toroSeleccionado;
  ToroInseminacion? _toroIaSeleccionado;
  final _pajuelaCtrl = TextEditingController();
  late final TextEditingController _fechaCtrl;
  bool _prenezPositiva = true;
  String _tipoParto = 'Parto eutócico normal';
  final _obsCtrl = TextEditingController();

  // Sub-formulario de Alta Automática de Cría (Parto)
  final _numCriaCtrl = TextEditingController();
  final _hierroCriaCtrl = TextEditingController();
  final _nombreCriaCtrl = TextEditingController();
  String _sexoCria = 'Hembra';
  String? _idRazaCria;
  final _pesoCriaCtrl = TextEditingController(text: '34.0');

  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final hoy = DateTime.now().toIso8601String().substring(0, 10);
    _fechaCtrl = TextEditingController(text: hoy);
    _hierroCriaCtrl.text = widget.vm.configuracion.hierroOficial;
    if (widget.vm.razas.isNotEmpty) {
      _idRazaCria = widget.vm.razas.first.idRaza;
    }
  }

  @override
  void dispose() {
    _filtroHembraCtrl.dispose();
    _pajuelaCtrl.dispose();
    _fechaCtrl.dispose();
    _obsCtrl.dispose();
    _numCriaCtrl.dispose();
    _hierroCriaCtrl.dispose();
    _nombreCriaCtrl.dispose();
    _pesoCriaCtrl.dispose();
    super.dispose();
  }

  void _seleccionarHembra(AnimalCache h) {
    setState(() {
      _hembraSeleccionada = h;
      _mostrarListaHembras = false;
      _filtroHembra = '';
      _filtroHembraCtrl.clear();
      if (_hierroCriaCtrl.text.trim().isEmpty) {
        _hierroCriaCtrl.text = widget.vm.configuracion.hierroOficial.isNotEmpty
            ? widget.vm.configuracion.hierroOficial
            : h.hierro;
      }
      final razaMadre = widget.vm.razas.where((r) => r.idRaza == h.idRaza);
      if (razaMadre.isNotEmpty) {
        _idRazaCria = razaMadre.first.idRaza;
      }
    });
  }

  void _prepararAccionRapida(AnimalCache hembra, String tipo) {
    _seleccionarHembra(hembra);
    setState(() {
      _tipoEvento = tipo;
      _tabIndex = 0;
    });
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

  Future<void> _dialogoNuevoToroIa() async {
    final codCtrl = TextEditingController();
    final nomCtrl = TextEditingController();
    final razaCtrl = TextEditingController(text: 'Brahman');
    final procCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🧪 Nuevo Toro de Inseminación'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Código de Pajuela *',
                  hintText: 'Ej: GYR-402',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nomCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre del Toro *',
                  hintText: 'Ej: Sultán IA',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: razaCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Raza *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: procCtrl,
                decoration: const InputDecoration(
                  labelText: 'Procedencia / Casa Genética (Opcional)',
                ),
              ),
            ],
          ),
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
    );
    if (ok == true &&
        codCtrl.text.trim().isNotEmpty &&
        nomCtrl.text.trim().isNotEmpty) {
      try {
        final (toro, _) = await widget.vm.crearToroInseminacion(
          codigoPajuela: codCtrl.text.trim(),
          nombreToro: nomCtrl.text.trim(),
          raza: razaCtrl.text.trim().isEmpty ? 'Mestizo' : razaCtrl.text.trim(),
          procedencia: procCtrl.text.trim(),
        );
        if (mounted) {
          setState(() => _toroIaSeleccionado = toro);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '✅ Toro IA "${toro.nombreToro}" (${toro.codigoPajuela}) registrado.',
              ),
            ),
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

  String _construirResultadoActual() {
    switch (_tipoEvento) {
      case 'Inseminación / Monta':
        return '$_tipoServicio registrada (Gestación proyectada)';
      case 'Diagnóstico Preñez':
        return _prenezPositiva
            ? 'Positiva (Gestante confirmada)'
            : 'Vacía / Negativa';
      case 'Secado':
        return 'Secado pre-parto iniciado (Vaca escotera)';
      case 'Parto':
        return _tipoParto;
      case 'Celo':
        return 'Celo franco observado';
      case 'Aborto':
        return 'Pérdida gestacional registrada';
      default:
        return _tipoEvento;
    }
  }

  Future<void> _guardarEvento() async {
    final vm = widget.vm;
    final hembra = _hembraSeleccionada;
    if (hembra == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Selecciona primero la vaca o novilla.'),
        ),
      );
      return;
    }

    DatosCriaDraft? draftCria;
    if (_tipoEvento == 'Parto') {
      final numCria = _numCriaCtrl.text.trim().replaceAll('#', '');
      final nombreCria = _nombreCriaCtrl.text.trim();
      final peso =
          double.tryParse(_pesoCriaCtrl.text.trim().replaceAll(',', '.')) ?? 0;
      if (numCria.isEmpty || peso <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              '⚠️ Completa el N° Identificador y un Peso al nacer válido (> 0 kg) de la cría.',
            ),
          ),
        );
        return;
      }
      final razaObj = vm.razas.firstWhere(
        (r) => r.idRaza == _idRazaCria,
        orElse: () => vm.razas.isNotEmpty
            ? vm.razas.first
            : const RazaBovina(
                idRaza: 'raz-mestiza',
                nombreRaza: 'Mestiza',
                esPersonalizada: false,
              ),
      );
      draftCria = DatosCriaDraft(
        numeroIdentificador: numCria,
        hierro: _hierroCriaCtrl.text.trim(),
        nombreAlias: nombreCria,
        sexo: _sexoCria,
        idRaza: razaObj.idRaza,
        nombreRaza: razaObj.nombreRaza,
        idLote: hembra.idLote,
        pesoNacerKg: peso,
      );
    }

    final usaIA = _tipoEvento == 'Inseminación / Monta' &&
        _tipoServicio == 'Inseminación Artificial';

    setState(() => _guardando = true);
    try {
      final (evento, cria, enNube) = await vm.registrarEventoReproductivo(
        hembra: hembra,
        tipoEvento: _tipoEvento,
        tipoServicio:
            _tipoEvento == 'Inseminación / Monta' ? _tipoServicio : null,
        machoReproductor: usaIA ? null : _toroSeleccionado,
        toroInseminacion: usaIA ? _toroIaSeleccionado : null,
        codigoPajuelaToroExterno: _pajuelaCtrl.text.trim(),
        fechaEventoIso: _fechaCtrl.text.trim(),
        resultado: _construirResultadoActual(),
        observaciones: _obsCtrl.text.trim(),
        datosCria: draftCria,
      );

      // Refrescar referencia local de la madre seleccionada
      final actualizada =
          vm.repo.obtenerAnimalPorNumeroO1(hembra.numeroIdentificador);
      setState(() {
        _hembraSeleccionada = actualizada;
        _obsCtrl.clear();
        if (cria != null) {
          _numCriaCtrl.clear();
          _nombreCriaCtrl.clear();
          _pesoCriaCtrl.text = '34.0';
        }
      });

      if (!mounted) return;
      final sufijoSync = enNube
          ? 'sincronizado en SQLite Cloud'
          : 'guardado en Teléfono (Cola FIFO)';
      final msg = cria != null
          ? '🐮 Parto registrado: #${hembra.numeroIdentificador} pasó a Vaca parida y se dio de alta a #${cria.numeroIdentificador} (${cria.condicionFisiologica}) — $sufijoSync.'
          : '🧬 ${evento.tipoEvento} de #${evento.numeroHembra} $sufijoSync.';

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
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
    final padron = vm.repo.listaPadronMemoria;
    final hembrasRepro = padron.where((a) => a.esHembraReproductiva).toList();
    final torosActivos = padron.where((a) => a.sexo == 'Macho').toList();
    final gestantes = hembrasRepro.where((a) => a.estaPrenada).toList();
    final vacasEscoteras = vm.ganadoEscotero;

    return RefreshIndicator(
      onRefresh: vm.refrescarVistaActual,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
        children: [
          // Encabezado del Módulo 5
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '🧬 Reproducción, Secado y Partos',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Montas, inseminación, preñez (>240 d), vacías, escotero y partos',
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
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AgroColors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AgroColors.primaryBorder),
                ),
                child: Text(
                  '🤰 ${gestantes.length} Gest.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AgroColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Selector de Sub-Vistas
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AgroColors.borderMedium),
            ),
            child: Row(
              children: [
                _TabPill(
                  label: '🧬 Registrar',
                  activo: _tabIndex == 0,
                  onTap: () => setState(() => _tabIndex = 0),
                ),
                _TabPill(
                  label: '📊 Control (${gestantes.length})',
                  activo: _tabIndex == 1,
                  onTap: () => setState(() => _tabIndex = 1),
                ),
                _TabPill(
                  label: '📜 Historial (${vm.historialReproduccion.length})',
                  activo: _tabIndex == 2,
                  onTap: () => setState(() => _tabIndex = 2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_tabIndex == 0)
            _buildTabRegistrar(vm, hembrasRepro, torosActivos)
          else if (_tabIndex == 1)
            _buildTabGestantesYSecado(vm, gestantes, vacasEscoteras)
          else
            _buildTabHistorial(vm),
        ],
      ),
    );
  }

  Widget _buildTabRegistrar(
    AppViewModel vm,
    List<AnimalCache> hembrasRepro,
    List<AnimalCache> torosActivos,
  ) {
    final q = _filtroHembra.trim().toLowerCase().replaceAll('#', '');
    final hembrasFiltradas = q.isEmpty
        ? hembrasRepro
        : hembrasRepro
            .where(
              (h) =>
                  h.numeroIdentificador.toLowerCase().contains(q) ||
                  h.nombreAlias.toLowerCase().contains(q) ||
                  h.condicionFisiologica.toLowerCase().contains(q),
            )
            .toList();

    final mostrarSelectorToro =
        _tipoEvento == 'Inseminación / Monta' || _tipoEvento == 'Parto';
    final alertaEndogamia =
        (_hembraSeleccionada != null && _toroSeleccionado != null)
            ? EventoReproductivoItem.detectarRiesgoEndogamia(
                _hembraSeleccionada!,
                _toroSeleccionado!,
              )
            : null;

    final proyectaGestacion = _tipoEvento == 'Inseminación / Monta' ||
        (_tipoEvento == 'Diagnóstico Preñez' && _prenezPositiva);
    final (fPartoEst, fSecadoEst, fMatEst) =
        EventoReproductivoItem.proyectarFechasGestacion(
      fechaServicioIso: _fechaCtrl.text.trim(),
      diasGestacionRef: vm.configuracion.diasGestacionRef,
      diasAlertaSecado: vm.configuracion.diasAlertaSecado,
    );

    final numCriaLimpio = _numCriaCtrl.text.trim().replaceAll('#', '');
    final colisionCria = numCriaLimpio.isNotEmpty
        ? vm.repo.obtenerAnimalPorNumeroO1(numCriaLimpio)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Selección de Hembra Reproductiva
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AgroColors.borderMedium, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '1. Seleccionar Vaca o Novilla',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 10),
              if (hembrasRepro.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AgroColors.warningBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AgroColors.warningBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Aún no hay vacas o novillas activas en el censo.',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AgroColors.warningText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => vm.navegarA(ModuloActivo.ganadoCenso),
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('Ir a Ganado / Censo para registrar'),
                      ),
                    ],
                  ),
                )
              else ...[
                TextField(
                  controller: _filtroHembraCtrl,
                  onTap: () => setState(() => _mostrarListaHembras = true),
                  onChanged: (v) => setState(() {
                    _filtroHembra = v;
                    _mostrarListaHembras = true;
                  }),
                  decoration: InputDecoration(
                    hintText:
                        'Toca para desplegar vacas o busca por #N° ID...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      onPressed: () => setState(
                        () => _mostrarListaHembras = !_mostrarListaHembras,
                      ),
                      icon: Icon(
                        _mostrarListaHembras
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                      ),
                    ),
                  ),
                ),
                if (_mostrarListaHembras) ...[
                  const SizedBox(height: 8),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 240),
                    decoration: BoxDecoration(
                      color: AgroColors.bgApp,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AgroColors.primaryBorder),
                    ),
                    child: hembrasFiltradas.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: Text(
                              'No se encontraron vacas o novillas con ese criterio.',
                              style: TextStyle(
                                fontSize: 13,
                                color: AgroColors.textMuted,
                              ),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: hembrasFiltradas.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              color: AgroColors.borderSubtle,
                            ),
                            itemBuilder: (ctx, idx) {
                              final h = hembrasFiltradas[idx];
                              final sel =
                                  _hembraSeleccionada?.idAnimal == h.idAnimal;
                              return ListTile(
                                dense: true,
                                selected: sel,
                                selectedTileColor: AgroColors.primaryLight,
                                leading: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: sel
                                        ? AgroColors.primary
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AgroColors.borderMedium,
                                    ),
                                  ),
                                  child: Text(
                                    '#${h.numeroIdentificador}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: sel
                                          ? Colors.white
                                          : AgroColors.primaryDark,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  h.etiquetaDisplay,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.8,
                                    fontWeight: FontWeight.w800,
                                    color: AgroColors.textMain,
                                  ),
                                ),
                                subtitle: Text(
                                  '${h.condicionFisiologica} • ${h.nombreRaza}${h.estaPrenada ? ' • 🤰 Preñada' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onTap: () => _seleccionarHembra(h),
                              );
                            },
                          ),
                  ),
                ],
                if (_hembraSeleccionada != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AgroColors.successBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AgroColors.successBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '✅ Seleccionada: ${_hembraSeleccionada!.etiquetaDisplay} • ${_hembraSeleccionada!.condicionFisiologica} • ${_hembraSeleccionada!.estaPrenada ? "Gestante 🤰" : "Vacía"}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AgroColors.successText,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => mostrarHojaVidaAnimal(
                            context,
                            vm,
                            _hembraSeleccionada!,
                          ),
                          child: const Text('Ficha'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 2. Tipo de Evento y Datos Reproductivos
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AgroColors.borderMedium, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '2. Evento Reproductivo y Fecha',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: EventoReproductivoItem.tiposEvento.map((tipo) {
                  final activo = _tipoEvento == tipo;
                  return ChoiceChip(
                    label: Text(tipo),
                    selected: activo,
                    selectedColor: AgroColors.primaryLight,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: activo
                          ? AgroColors.primaryDark
                          : AgroColors.textMain,
                    ),
                    onSelected: (_) => setState(() => _tipoEvento = tipo),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),

              // Fecha del Evento
              TextField(
                controller: _fechaCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Fecha del Evento (AAAA-MM-DD)',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.calendar_today_rounded),
                    onPressed: _elegirFecha,
                  ),
                ),
              ),

              if (_tipoEvento == 'Diagnóstico Preñez') ...[
                const SizedBox(height: 14),
                const Text(
                  'Resultado de Palpación / Ecografía:',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AgroColors.textMain,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _OptionCardButton(
                        label: '🤰 Positiva (Gestante)',
                        activo: _prenezPositiva,
                        onTap: () => setState(() => _prenezPositiva = true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _OptionCardButton(
                        label: '⚪ Vacía / Negativa',
                        activo: !_prenezPositiva,
                        onTap: () => setState(() => _prenezPositiva = false),
                      ),
                    ),
                  ],
                ),
              ],

              if (mostrarSelectorToro) ...[
                if (_tipoEvento == 'Inseminación / Monta') ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Tipo de Servicio:',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AgroColors.textMain,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _OptionCardButton(
                          label: '🐂 Monta Natural',
                          activo: _tipoServicio == 'Monta Natural',
                          onTap: () =>
                              setState(() => _tipoServicio = 'Monta Natural'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _OptionCardButton(
                          label: '🧪 Inseminación',
                          activo: _tipoServicio == 'Inseminación Artificial',
                          onTap: () => setState(
                            () => _tipoServicio = 'Inseminación Artificial',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                if (_tipoEvento == 'Inseminación / Monta' &&
                    _tipoServicio == 'Inseminación Artificial') ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(
                            'rep_tia_${vm.torosInseminacion.length}_${_toroIaSeleccionado?.idToroIa}',
                          ),
                          initialValue: vm.torosInseminacion.any(
                            (t) =>
                                t.idToroIa == _toroIaSeleccionado?.idToroIa,
                          )
                              ? _toroIaSeleccionado!.idToroIa
                              : '',
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Toro de Inseminación (Pajuela)',
                          ),
                          items: [
                            const DropdownMenuItem<String>(
                              value: '',
                              child: Text(
                                'Seleccionar toro de inseminación / pajuela...',
                              ),
                            ),
                            ...vm.torosInseminacion.map(
                              (t) => DropdownMenuItem<String>(
                                value: t.idToroIa,
                                child: Text(
                                  '${t.codigoPajuela} • ${t.nombreToro} (${t.raza})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: (val) {
                            setState(() {
                              _toroIaSeleccionado = (val == null || val.isEmpty)
                                  ? null
                                  : vm.torosInseminacion
                                      .where((t) => t.idToroIa == val)
                                      .firstOrNull;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 54,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(104, 54),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: _dialogoNuevoToroIa,
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Pajuela'),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  DropdownButtonFormField<String>(
                    initialValue: _toroSeleccionado?.idAnimal ?? '',
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: _tipoEvento == 'Parto'
                          ? 'Padre / Reproductor de la Cría (Opcional)'
                          : 'Padrote Utilizado del Censo (Solo Machos)',
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('Sin toro del censo / Externo'),
                      ),
                      ...torosActivos.map(
                        (t) => DropdownMenuItem<String>(
                          value: t.idAnimal,
                          child: Text(
                            '#${t.numeroIdentificador}${t.nombreAlias.isNotEmpty ? ' - ${t.nombreAlias}' : ''} (${t.condicionFisiologica})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        if (val == null || val.isEmpty) {
                          _toroSeleccionado = null;
                        } else {
                          _toroSeleccionado = torosActivos
                              .where((t) => t.idAnimal == val)
                              .firstOrNull;
                        }
                      });
                    },
                  ),
                  if (_toroSeleccionado == null) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pajuelaCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Código / Nombre de Toro Externo (Opcional)',
                        hintText: 'Ej. Pajuela Girolando GYR-402',
                      ),
                    ),
                  ],
                ],
                if (alertaEndogamia != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: AgroColors.dangerBg,
                      borderRadius: BorderRadius.circular(12),
                      border:
                          Border.all(color: AgroColors.dangerBorder, width: 1.8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('⚠️ ', style: TextStyle(fontSize: 18)),
                        Expanded(
                          child: Text(
                            alertaEndogamia,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AgroColors.dangerText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],

              if (proyectaGestacion) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AgroColors.tankBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AgroColors.tankBorder, width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '📅 Proyección Automática de Gestación y Secado',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AgroColors.tankText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        children: [
                          Text(
                            '🐮 Parto Estimado (+${vm.configuracion.diasGestacionRef}d): $fPartoEst',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AgroColors.textMain,
                            ),
                          ),
                          Text(
                            '🛑 Alerta Secado (-${vm.configuracion.diasAlertaSecado}d): $fSecadoEst',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AgroColors.warningText,
                            ),
                          ),
                          Text(
                            '🏡 Maternidad (-15d): $fMatEst',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AgroColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],

              if (_tipoEvento == 'Secado') ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: AgroColors.warningBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AgroColors.warningBorder),
                  ),
                  child: const Text(
                    '🛑 Al confirmar el Secado, la hembra cambiará automáticamente a condición "Vaca escotera" para descanso mamario pre-parto y saldrá de la planilla de ordeño activo.',
                    style: TextStyle(
                      fontSize: 13.2,
                      fontWeight: FontWeight.w700,
                      color: AgroColors.warningText,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 14),
              TextField(
                controller: _obsCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Observaciones de Campo (Opcional)',
                  hintText: 'Condición corporal, hallazgos veterinarios, hora...',
                ),
              ),
            ],
          ),
        ),

        // 3. Sub-Formulario Condicional de Alta Automática de Cría en Parto
        if (_tipoEvento == 'Parto') ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AgroColors.successBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AgroColors.primaryBorder, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '🐮 3. Alta Automática de Cría en Censo Activo',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AgroColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _hembraSeleccionada != null
                      ? 'La madre #${_hembraSeleccionada!.numeroIdentificador} pasará automáticamente a "Vaca parida" (habilitada en ordeño) y la cría quedará vinculada a Madre #${_hembraSeleccionada!.numeroIdentificador}.'
                      : 'La madre pasará automáticamente a "Vaca parida" y el becerro/a se inscribirá de inmediato en el padrón.',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AgroColors.successText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _tipoParto,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Condición del Parto',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Parto eutócico normal',
                      child: Text('Parto eutócico normal (Sin complicaciones)'),
                    ),
                    DropdownMenuItem(
                      value: 'Parto asistido',
                      child: Text('Parto asistido / Distócico atendido'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _tipoParto = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _numCriaCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'N° Identificador Único de la Cría (Arete) *',
                    hintText: 'Ej. 305',
                    errorText: colisionCria != null
                        ? 'Ocupado en censo activo por "${colisionCria.nombreAlias}"'
                        : null,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nombreCriaCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nombre o Alias de la Cría (Opcional)',
                    hintText: 'Ej. Lucerito (puedes dejarlo vacío)',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _OptionCardButton(
                        label: '🐮 Hembra (Becerra)',
                        activo: _sexoCria == 'Hembra',
                        onTap: () => setState(() => _sexoCria = 'Hembra'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _OptionCardButton(
                        label: '🐂 Macho (Becerro)',
                        activo: _sexoCria == 'Macho',
                        onTap: () => setState(() => _sexoCria = 'Macho'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: vm.razas.any((r) => r.idRaza == _idRazaCria)
                      ? _idRazaCria
                      : (vm.razas.isNotEmpty ? vm.razas.first.idRaza : null),
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Raza de la Cría',
                  ),
                  items: vm.razas
                      .map(
                        (r) => DropdownMenuItem<String>(
                          value: r.idRaza,
                          child: Text(r.nombreRaza),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _idRazaCria = v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _pesoCriaCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Peso al Nacer (kg) *',
                          hintText: '34.0',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _hierroCriaCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Hierro (Editable)',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 18),
        ElevatedButton.icon(
          onPressed: _guardando ? null : _guardarEvento,
          icon: _guardando
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Colors.white,
                  ),
                )
              : Icon(
                  _tipoEvento == 'Parto'
                      ? Icons.pets_rounded
                      : Icons.check_circle_outline_rounded,
                ),
          label: Text(
            _tipoEvento == 'Parto'
                ? 'Registrar Parto y Dar de Alta Cría'
                : 'Guardar Evento Reproductivo',
          ),
        ),
      ],
    );
  }

  Widget _buildTabGestantesYSecado(
    AppViewModel vm,
    List<AnimalCache> gestantes,
    List<AnimalCache> vacasEscoteras,
  ) {
    final hoyIso = DateTime.now().toIso8601String().substring(0, 10);
    final porParir = vm.vacasPorParir240;
    final vacasVacias = vm.vacasVacias;
    final novillasVacias = vm.novillasVacias;

    List<AnimalCache> listaActiva;
    String mensajeVacio;
    switch (_subFiltroControl) {
      case 'POR_PARIR_240':
        listaActiva = porParir;
        mensajeVacio =
            'Ninguna hembra supera los 240 días de preñez en este momento.';
      case 'VACAS_VACIAS':
        listaActiva = vacasVacias;
        mensajeVacio = 'No hay vacas vacías pendientes de servicio.';
      case 'NOVILLAS_VACIAS':
        listaActiva = novillasVacias;
        mensajeVacio = 'No hay novillas vacías registradas.';
      case 'ESCOTERO':
        listaActiva = vacasEscoteras;
        mensajeVacio = 'No hay ganado en categoría Vaca escotera para revisar.';
      default:
        listaActiva = gestantes;
        mensajeVacio =
            'No hay vacas ni novillas marcadas como gestantes en este momento.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Selector de Listados Reproductivos Rev 4.0
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AgroColors.borderMedium),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '📊 Control Reproductivo del Rebaño',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text('🤰 Gestantes (${gestantes.length})'),
                    selected: _subFiltroControl == 'GESTANTES',
                    selectedColor: AgroColors.primaryLight,
                    onSelected: (_) =>
                        setState(() => _subFiltroControl = 'GESTANTES'),
                  ),
                  ChoiceChip(
                    label: Text('🔔 Por parir >240d (${porParir.length})'),
                    selected: _subFiltroControl == 'POR_PARIR_240',
                    selectedColor: AgroColors.warningBg,
                    onSelected: (_) =>
                        setState(() => _subFiltroControl = 'POR_PARIR_240'),
                  ),
                  ChoiceChip(
                    label: Text('🐄 Vacas vacías (${vacasVacias.length})'),
                    selected: _subFiltroControl == 'VACAS_VACIAS',
                    selectedColor: AgroColors.primaryLight,
                    onSelected: (_) =>
                        setState(() => _subFiltroControl = 'VACAS_VACIAS'),
                  ),
                  ChoiceChip(
                    label: Text('🐮 Novillas vacías (${novillasVacias.length})'),
                    selected: _subFiltroControl == 'NOVILLAS_VACIAS',
                    selectedColor: AgroColors.primaryLight,
                    onSelected: (_) =>
                        setState(() => _subFiltroControl = 'NOVILLAS_VACIAS'),
                  ),
                  ChoiceChip(
                    label: Text('🔍 Escotero (${vacasEscoteras.length})'),
                    selected: _subFiltroControl == 'ESCOTERO',
                    selectedColor: AgroColors.warningBg,
                    onSelected: (_) =>
                        setState(() => _subFiltroControl = 'ESCOTERO'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (listaActiva.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AgroColors.borderSubtle),
            ),
            child: Text(
              mensajeVacio,
              style: const TextStyle(color: AgroColors.textMuted, fontSize: 14),
            ),
          )
        else
          ...listaActiva.map((g) {
            final ultimoEv = vm.historialReproduccion
                .where(
                  (e) =>
                      e.numeroHembra == g.numeroIdentificador &&
                      e.fechaEstimadaParto != null,
                )
                .firstOrNull;
            final esEscotera = g.esVacaEscotera;
            final requiereSecadoPronto = !esEscotera &&
                g.estaPrenada &&
                ultimoEv?.fechaAlertaSecado != null &&
                ultimoEv!.fechaAlertaSecado!.compareTo(hoyIso) <= 0;
            final alertaCard = g.porParir240 ||
                requiereSecadoPronto ||
                (esEscotera && !g.estaPrenada);

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: alertaCard ? AgroColors.warningBg : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: alertaCard
                      ? AgroColors.warningBorder
                      : AgroColors.primaryBorder,
                  width: 1.6,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '#${g.numeroIdentificador}${g.nombreAlias.isNotEmpty ? ' • ${g.nombreAlias}' : ''}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.textMain,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: g.porParir240
                              ? AgroColors.warningBg
                              : (g.estaPrenada
                                  ? AgroColors.primaryLight
                                  : AgroColors.bgApp),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: g.porParir240
                                ? AgroColors.warningBorder
                                : AgroColors.primaryBorder,
                          ),
                        ),
                        child: Text(
                          g.estaPrenada
                              ? (g.diasPrenez != null
                                  ? '🤰 ${g.diasPrenez} d'
                                  : '🤰 ${g.condicionFisiologica}')
                              : '⚪ ${g.condicionFisiologica} (Vacía)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: g.porParir240
                                ? AgroColors.warningText
                                : AgroColors.primaryDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (g.estaPrenada)
                    Text(
                      [
                        if (g.diasPrenez != null)
                          '⏱️ ${g.diasPrenez} días de preñez',
                        if (g.tipoServicioActual != null) g.tipoServicioActual!,
                        if (ultimoEv?.fechaEstimadaParto != null)
                          '📅 Parto est: ${ultimoEv!.fechaEstimadaParto}',
                      ].join(' • ').isNotEmpty
                          ? [
                              if (g.diasPrenez != null)
                                '⏱️ ${g.diasPrenez} días de preñez',
                              if (g.tipoServicioActual != null)
                                g.tipoServicioActual!,
                              if (ultimoEv?.fechaEstimadaParto != null)
                                '📅 Parto est: ${ultimoEv!.fechaEstimadaParto}',
                            ].join(' • ')
                          : 'Gestación activa registrada.',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AgroColors.textMuted,
                      ),
                    )
                  else
                    Text(
                      g.diasVaciaPostParto != null
                          ? '⏳ ${g.diasVaciaPostParto} días vacía después del parto (${g.fechaUltimoParto})${g.nombreLote != null ? ' • 📍 ${g.nombreLote}' : ''}'
                          : 'Sin fecha de último parto registrada${g.nombreLote != null ? ' • 📍 ${g.nombreLote}' : ''}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AgroColors.textMuted,
                      ),
                    ),
                  if (g.porParir240) ...[
                    const SizedBox(height: 6),
                    const Text(
                      '🔔 Supera los 240 días de preñez: preparar potrero de maternidad.',
                      style: TextStyle(
                        fontSize: 12.8,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.warningText,
                      ),
                    ),
                  ] else if (esEscotera && !g.estaPrenada) ...[
                    const SizedBox(height: 6),
                    const Text(
                      '🔍 Vaca escotera vacía: revisar palpación o programar servicio.',
                      style: TextStyle(
                        fontSize: 12.8,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.warningText,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (!g.estaPrenada)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(140, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          onPressed: () => _prepararAccionRapida(
                            g,
                            'Inseminación / Monta',
                          ),
                          icon: const Icon(Icons.favorite_outline, size: 18),
                          label: const Text('Registrar Servicio'),
                        ),
                      if (g.estaPrenada && !esEscotera)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(130, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () => _prepararAccionRapida(g, 'Secado'),
                          icon: const Icon(Icons.pause_circle_outline, size: 18),
                          label: const Text('Iniciar Secado'),
                        ),
                      if (g.estaPrenada)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(140, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          onPressed: () => _prepararAccionRapida(g, 'Parto'),
                          icon: const Icon(Icons.pets_rounded, size: 18),
                          label: const Text('Registrar Parto'),
                        ),
                      TextButton(
                        onPressed: () => mostrarHojaVidaAnimal(context, vm, g),
                        child: const Text('Hoja de Vida'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),

        const SizedBox(height: 16),
        // Catálogo rápido de Toros de Inseminación (Pajuelas)
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AgroColors.borderMedium),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      '🧪 Toros de Inseminación (${vm.torosInseminacion.length})',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: _dialogoNuevoToroIa,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Registrar Pajuela'),
                  ),
                ],
              ),
              if (vm.torosInseminacion.isEmpty)
                const Text(
                  'Aún no has registrado toros de inseminación (pajuelas) en el catálogo.',
                  style: TextStyle(fontSize: 13, color: AgroColors.textMuted),
                )
              else
                ...vm.torosInseminacion.map(
                  (t) => Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '• ${t.codigoPajuela} — ${t.nombreToro} (${t.raza})${t.procedencia != null ? ' • ${t.procedencia}' : ''}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AgroColors.textMain,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabHistorial(AppViewModel vm) {
    final items = vm.historialReproduccion;
    if (items.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AgroColors.borderSubtle),
        ),
        child: const Text(
          'Aún no se han registrado eventos reproductivos o partos en el historial.',
          style: TextStyle(color: AgroColors.textMuted, fontSize: 14.5),
        ),
      );
    }

    return Column(
      children: items.map((ev) {
        final esParto = ev.tipoEvento == 'Parto';
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: esParto
                  ? AgroColors.primaryBorder
                  : AgroColors.borderMedium,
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
                      '${esParto ? "🐮" : "🧬"} ${ev.tipoEvento} • #${ev.numeroHembra} (${ev.nombreHembra})',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                  ),
                  Text(
                    ev.fechaEvento,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AgroColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                ev.resultado,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (ev.numeroCria != null)
                    _MiniBadge(
                      texto: '🐮 Cría inscrita: #${ev.numeroCria}',
                      bg: AgroColors.successBg,
                      fg: AgroColors.successText,
                    ),
                  if (ev.tipoServicio != null)
                    _MiniBadge(
                      texto: ev.tipoServicio == 'Inseminación Artificial'
                          ? '🧪 Inseminación Artificial'
                          : '🐂 Monta Natural',
                      bg: AgroColors.primaryLight,
                      fg: AgroColors.primaryDark,
                    ),
                  if (ev.nombreToroIa != null)
                    _MiniBadge(
                      texto:
                          '🧪 ${ev.nombreToroIa}${ev.codigoToroIa != null ? ' (${ev.codigoToroIa})' : ''}',
                      bg: AgroColors.bgApp,
                      fg: AgroColors.textMain,
                    ),
                  if (ev.numeroMacho != null)
                    _MiniBadge(
                      texto: '🐂 Toro #${ev.numeroMacho}',
                      bg: AgroColors.bgApp,
                      fg: AgroColors.textMain,
                    ),
                  if (ev.fechaEstimadaParto != null)
                    _MiniBadge(
                      texto: '📅 Parto est: ${ev.fechaEstimadaParto}',
                      bg: AgroColors.tankBg,
                      fg: AgroColors.tankText,
                    ),
                  if (ev.pendienteSync)
                    const _MiniBadge(
                      texto: '⏳ Cola Local FIFO',
                      bg: AgroColors.warningBg,
                      fg: AgroColors.warningText,
                    ),
                ],
              ),
              if (ev.observaciones != null && ev.observaciones!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '📝 ${ev.observaciones}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AgroColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool activo;
  final VoidCallback onTap;

  const _TabPill({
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

class _OptionCardButton extends StatelessWidget {
  final String label;
  final bool activo;
  final VoidCallback onTap;

  const _OptionCardButton({
    required this.label,
    required this.activo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: activo ? AgroColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: activo ? AgroColors.primaryDark : AgroColors.borderMedium,
            width: 1.6,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: activo ? Colors.white : AgroColors.textMain,
          ),
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final String texto;
  final Color bg;
  final Color fg;

  const _MiniBadge({
    required this.texto,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
