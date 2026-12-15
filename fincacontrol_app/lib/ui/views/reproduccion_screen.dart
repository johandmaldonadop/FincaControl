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
  int _tabIndex = 0; // 0: Registrar, 1: Gestantes y Secado, 2: Historial

  String _filtroHembra = '';
  AnimalCache? _hembraSeleccionada;
  String _tipoEvento = 'Inseminación / Monta';
  AnimalCache? _toroSeleccionado;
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

  String _construirResultadoActual() {
    switch (_tipoEvento) {
      case 'Inseminación / Monta':
        return 'Servicio registrado (Gestación proyectada)';
      case 'Diagnóstico Preñez':
        return _prenezPositiva
            ? 'Positiva (Gestante confirmada)'
            : 'Vacía / Negativa';
      case 'Secado':
        return 'Secado pre-parto iniciado (Vaca seca)';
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
          content: Text('⚠️ Selecciona primero la vaca o novilla de vientre.'),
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
        pesoNacerKg: peso,
      );
    }

    setState(() => _guardando = true);
    try {
      final (evento, cria, enNube) = await vm.registrarEventoReproductivo(
        hembra: hembra,
        tipoEvento: _tipoEvento,
        machoReproductor: _toroSeleccionado,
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
          ? '🐮 Parto registrado: #${hembra.numeroIdentificador} pasó a Vaca parida y se dio de alta a #${cria.numeroIdentificador} (${cria.nombreAlias} • ${cria.condicionFisiologica}) — $sufijoSync.'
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
    final torosActivos = padron.where((a) => a.esToroReproductor).toList();
    final gestantes =
        hembrasRepro.where((a) => a.estaPrenada).toList();
    final vacasSecas = hembrasRepro
        .where((a) => a.condicionFisiologica.toLowerCase() == 'vaca seca')
        .toList();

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
                      'Control de montas, gestación, secado pre-parto y alta automática de crías',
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
                  label: '🤰 Gestantes (${gestantes.length})',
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
            _buildTabGestantesYSecado(vm, gestantes, vacasSecas)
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
        ? hembrasRepro.take(8).toList()
        : hembrasRepro
            .where(
              (h) =>
                  h.numeroIdentificador.toLowerCase().contains(q) ||
                  h.nombreAlias.toLowerCase().contains(q),
            )
            .take(10)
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
                '1. Seleccionar Vaca o Novilla de Vientre',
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
                        'Aún no hay vacas o novillas de vientre activas en el censo.',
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
                  onChanged: (v) => setState(() => _filtroHembra = v),
                  decoration: const InputDecoration(
                    hintText: 'Buscar por N° Identificador o nombre...',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: hembrasFiltradas.map((h) {
                    final sel = _hembraSeleccionada?.idAnimal == h.idAnimal;
                    return InkWell(
                      onTap: () => _seleccionarHembra(h),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: sel ? AgroColors.primary : AgroColors.bgApp,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: sel
                                ? AgroColors.primaryDark
                                : AgroColors.borderMedium,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          '#${h.numeroIdentificador} ${h.nombreAlias} • ${h.condicionFisiologica}${h.estaPrenada ? ' 🤰' : ''}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: sel ? Colors.white : AgroColors.textMain,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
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
                            '✅ Hembra activa: #${_hembraSeleccionada!.numeroIdentificador} (${_hembraSeleccionada!.nombreAlias}) • ${_hembraSeleccionada!.condicionFisiologica} • ${_hembraSeleccionada!.estaPrenada ? "Gestante 🤰" : "No preñada"}',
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
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _toroSeleccionado?.idAnimal ?? '',
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _tipoEvento == 'Parto'
                        ? 'Padre / Reproductor de la Cría (Opcional)'
                        : 'Toro Reproductor del Censo (Genealogía por N° ID)',
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: '',
                      child: Text('Sin toro del censo / Pajuela externa'),
                    ),
                    ...torosActivos.map(
                      (t) => DropdownMenuItem<String>(
                        value: t.idAnimal,
                        child: Text(
                          '#${t.numeroIdentificador} - ${t.nombreAlias} (${t.nombreRaza})',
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
                      labelText: 'Código de Pajuela / Toro Externo (Opcional)',
                      hintText: 'Ej. Pajuela Girolando GYR-402',
                    ),
                  ),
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
                    '🛑 Al confirmar el Secado, la hembra cambiará automáticamente a condición "Vaca seca" para descanso mamario pre-parto y saldrá de la planilla de ordeño activo.',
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
    List<AnimalCache> vacasSecas,
  ) {
    final hoyIso = DateTime.now().toIso8601String().substring(0, 10);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Resumen rápido de parámetros reproductivos
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AgroColors.borderMedium),
          ),
          child: Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              Text(
                '🤰 Gestantes: ${gestantes.length}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AgroColors.primaryDark,
                ),
              ),
              Text(
                '🛑 En Secado: ${vacasSecas.length}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AgroColors.warningText,
                ),
              ),
              Text(
                '⚙️ Ciclo finca: ${vm.configuracion.diasGestacionRef} d gestación / secado -${vm.configuracion.diasAlertaSecado} d',
                style: const TextStyle(
                  fontSize: 13,
                  color: AgroColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (gestantes.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AgroColors.borderSubtle),
            ),
            child: const Text(
              'No hay vacas ni novillas marcadas como gestantes en este momento. Registra una monta o diagnóstico positivo en la pestaña "Registrar".',
              style: TextStyle(color: AgroColors.textMuted, fontSize: 14.5),
            ),
          )
        else
          ...gestantes.map((g) {
            final ultimoEv = vm.historialReproduccion
                .where(
                  (e) =>
                      e.numeroHembra == g.numeroIdentificador &&
                      e.fechaEstimadaParto != null,
                )
                .firstOrNull;
            final esSeca =
                g.condicionFisiologica.toLowerCase() == 'vaca seca';
            final requiereSecadoPronto = !esSeca &&
                ultimoEv?.fechaAlertaSecado != null &&
                ultimoEv!.fechaAlertaSecado!.compareTo(hoyIso) <= 0;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: requiereSecadoPronto
                    ? AgroColors.warningBg
                    : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: requiereSecadoPronto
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
                          '#${g.numeroIdentificador} • ${g.nombreAlias}',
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
                          color: esSeca
                              ? AgroColors.warningBg
                              : AgroColors.primaryLight,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: esSeca
                                ? AgroColors.warningBorder
                                : AgroColors.primaryBorder,
                          ),
                        ),
                        child: Text(
                          esSeca ? '🛑 Vaca Seca' : '🤰 ${g.condicionFisiologica}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: esSeca
                                ? AgroColors.warningText
                                : AgroColors.primaryDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (ultimoEv != null)
                    Text(
                      '📅 Parto estimado: ${ultimoEv.fechaEstimadaParto ?? "N/D"}  •  🛑 Secado meta: ${ultimoEv.fechaAlertaSecado ?? "N/D"}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AgroColors.textMuted,
                      ),
                    )
                  else
                    const Text(
                      'Gestación activa registrada desde inventario de censo.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AgroColors.textMuted,
                      ),
                    ),
                  if (requiereSecadoPronto) ...[
                    const SizedBox(height: 6),
                    const Text(
                      '⚠️ Fecha meta de secado alcanzada: iniciar descanso mamario pre-parto.',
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
                      if (!esSeca)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(130, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () => _prepararAccionRapida(g, 'Secado'),
                          icon: const Icon(Icons.pause_circle_outline, size: 18),
                          label: const Text('Iniciar Secado'),
                        ),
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
