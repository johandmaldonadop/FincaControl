import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

Future<void> mostrarHojaVidaAnimal(
  BuildContext context,
  AppViewModel vm,
  AnimalCache animalBase,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => _HojaVidaModalBody(vm: vm, animalBase: animalBase),
  );
}

class _HojaVidaModalBody extends StatefulWidget {
  final AppViewModel vm;
  final AnimalCache animalBase;

  const _HojaVidaModalBody({
    required this.vm,
    required this.animalBase,
  });

  @override
  State<_HojaVidaModalBody> createState() => _HojaVidaModalBodyState();
}

class _HojaVidaModalBodyState extends State<_HojaVidaModalBody> {
  HojaVidaAnimal? _hoja;
  bool _cargando = true;
  String? _tabHistorialSeleccionado;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final res = await widget.vm.consultarHojaVidaAnimal(widget.animalBase);
    if (mounted) {
      setState(() {
        _hoja = res;
        _cargando = false;
      });
    }
  }

  Future<void> _abrirDialogoFallecimiento(AnimalCache a) async {
    final fechaCtrl = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    String causa = RegistroMuerteAnimal.causasComunes.first;
    final obsCtrl = TextEditingController();
    bool procesando = false;
    String? errorModal;

    final registrado = await showDialog<bool>(
      context: context,
      builder: (dCtx) {
        return StatefulBuilder(
          builder: (dCtx, setModal) {
            return AlertDialog(
              title: Text('🪦 Registrar Fallecimiento: ${a.etiquetaDisplay}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AgroColors.dangerBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AgroColors.dangerBorder),
                      ),
                      child: Text(
                        'El animal saldrá del inventario activo, se conservará su historial y el N° #${a.numeroIdentificador} quedará liberado.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AgroColors.dangerText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (errorModal != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        '🚫 $errorModal',
                        style: const TextStyle(
                          fontSize: 12.8,
                          fontWeight: FontWeight.w700,
                          color: AgroColors.dangerText,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: fechaCtrl,
                      readOnly: true,
                      onTap: () async {
                        final ini =
                            DateTime.tryParse(fechaCtrl.text) ?? DateTime.now();
                        final picked = await showDatePicker(
                          context: dCtx,
                          initialDate: ini,
                          firstDate: DateTime(2015),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setModal(() {
                            fechaCtrl.text =
                                picked.toIso8601String().substring(0, 10);
                          });
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'Fecha de Fallecimiento *',
                        suffixIcon: Icon(Icons.calendar_today_rounded, size: 18),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: causa,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Causa Probable *',
                      ),
                      items: RegistroMuerteAnimal.causasComunes
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setModal(() => causa = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: obsCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Observaciones (Opcional)',
                        hintText: 'Detalles veterinarios o del suceso...',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      procesando ? null : () => Navigator.pop(dCtx, false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AgroColors.dangerText,
                  ),
                  onPressed: procesando
                      ? null
                      : () async {
                          setModal(() {
                            procesando = true;
                            errorModal = null;
                          });
                          try {
                            final (reg, enNube) =
                                await widget.vm.registrarFallecimientoAnimal(
                              animal: a,
                              fechaFallecimientoIso: fechaCtrl.text.trim(),
                              causa: causa,
                              observaciones: obsCtrl.text.trim(),
                            );
                            if (dCtx.mounted) Navigator.pop(dCtx, true);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    enNube
                                        ? '🪦 Fallecimiento de ${reg.etiquetaDisplay} registrado. N° #${reg.numeroIdentificador} liberado.'
                                        : '📱 Fallecimiento guardado localmente. N° #${reg.numeroIdentificador} liberado.',
                                  ),
                                ),
                              );
                            }
                          } catch (e) {
                            setModal(() {
                              procesando = false;
                              errorModal = e.toString();
                            });
                          }
                        },
                  child: Text(
                    procesando ? 'Guardando...' : 'Confirmar Fallecimiento',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (registrado == true && mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _abrirDialogoVentaCanal(AnimalCache a) async {
    final pesoCtrl =
        TextEditingController(text: a.ultimoPesoKg.toStringAsFixed(1));
    final rendCtrl = TextEditingController(text: '53.0');
    final precioCtrl = TextEditingController(
      text: widget.vm.configuracion.precioRefCarneKg.toStringAsFixed(2),
    );
    final compradorCtrl = TextEditingController();
    final hoyIso = DateTime.now().toIso8601String().substring(0, 10);
    bool procesando = false;
    String? errorModal;

    final vendido = await showDialog<bool>(
      context: context,
      builder: (dCtx) {
        return StatefulBuilder(
          builder: (dCtx, setModal) {
            final pv = double.tryParse(pesoCtrl.text.trim()) ?? 0.0;
            final rd = double.tryParse(rendCtrl.text.trim()) ?? 53.0;
            final pr = double.tryParse(precioCtrl.text.trim()) ?? 0.0;
            final pesoCanalEst = pv * (rd / 100.0);
            final totalUsd = pv * pr;

            return AlertDialog(
              title: Text('🥩 Venta en Canal: #${a.numeroIdentificador}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${a.nombreAlias} • ${a.condicionFisiologica} (${a.nombreRaza})',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AgroColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AgroColors.warningBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AgroColors.warningBorder),
                      ),
                      child: Text(
                        'Al confirmar, se desincorpora la res del censo activo, se acredita el ingreso y el N° #${a.numeroIdentificador} queda libre para futuras crías.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AgroColors.warningText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (errorModal != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        '🚫 $errorModal',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AgroColors.dangerText,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: pesoCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setModal(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Peso Vivo Final (kg) *',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: rendCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setModal(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Rendimiento (%)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: precioCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setModal(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Precio (\$/kg) *',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: compradorCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Matadero / Comprador *',
                        hintText: 'Ej: Frigorífico Regional',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AgroColors.successBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AgroColors.successBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Peso Canal Est.: ${pesoCanalEst.toStringAsFixed(1)} kg',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AgroColors.textMain,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Ingreso Total: \$ ${totalUsd.toStringAsFixed(2)} USD',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AgroColors.successText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      procesando ? null : () => Navigator.pop(dCtx, false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: procesando
                      ? null
                      : () async {
                          if (pv <= 0 || pr <= 0) {
                            setModal(() {
                              errorModal =
                                  'Ingresa peso vivo y precio mayores a 0.';
                            });
                            return;
                          }
                          if (compradorCtrl.text.trim().isEmpty) {
                            setModal(() {
                              errorModal =
                                  'Indica el nombre del comprador o matadero.';
                            });
                            return;
                          }
                          setModal(() {
                            procesando = true;
                            errorModal = null;
                          });
                          try {
                            final (reg, enNube) =
                                await widget.vm.liquidarVentaCanal(
                              animal: a,
                              fechaBeneficio: hoyIso,
                              pesoVivoKg: pv,
                              rendimientoCanalPct: rd,
                              precioKg: pr,
                              compradorMatadero: compradorCtrl.text.trim(),
                            );
                            if (dCtx.mounted) {
                              Navigator.pop(dCtx, true);
                            }
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    enNube
                                        ? '✅ Venta en canal registrada (\$${reg.montoTotal.toStringAsFixed(2)}). N° #${reg.idNumeroLiberado} liberado.'
                                        : '📱 Venta guardada en el teléfono y N° #${reg.idNumeroLiberado} liberado. Se sincronizará al detectar red.',
                                  ),
                                ),
                              );
                            }
                          } catch (e) {
                            setModal(() {
                              procesando = false;
                              errorModal = e.toString();
                            });
                          }
                        },
                  child: Text(procesando ? 'Procesando...' : 'Confirmar Venta'),
                ),
              ],
            );
          },
        );
      },
    );

    if (vendido == true && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _hoja?.animal ?? widget.animalBase;
    final admitePrenez =
        ReglasZootecnicas.admitePrenez(a.sexo, a.condicionFisiologica);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.84,
      minChildSize: 0.55,
      maxChildSize: 0.94,
      builder: (ctx, scrollCtrl) {
        return ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AgroColors.borderMedium,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),

            // Cabecera de Identidad Individual
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AgroColors.primaryLight,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AgroColors.primaryBorder),
                  ),
                  child: Text(
                    '#${a.numeroIdentificador}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: AgroColors.primaryDark,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.etiquetaDisplay,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AgroColors.textMain,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${a.sexo == 'Macho' ? '🐂 Macho' : '🐄 Hembra'} • ${a.condicionFisiologica} • ${a.nombreRaza}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AgroColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Semáforo Sanitario de Inocuidad
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: a.tieneRetiroActivo
                    ? AgroColors.dangerBg
                    : AgroColors.successBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: a.tieneRetiroActivo
                      ? AgroColors.dangerBorder
                      : AgroColors.successBorder,
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Text(
                    a.tieneRetiroActivo ? '🚨' : '🟢',
                    style: const TextStyle(fontSize: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      a.tieneRetiroActivo
                          ? 'RETIRO SANITARIO ACTIVO — Leche hasta: ${a.retiroLecheHasta ?? "N/A"} • Carne hasta: ${a.retiroCarneHasta ?? "N/A"}'
                          : 'Libre de Tiempo de Retiro (Leche y Carne aptas)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: a.tieneRetiroActivo
                            ? AgroColors.dangerText
                            : AgroColors.successText,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Ficha Técnica (Hierro, Peso, Nacimiento, Propósito y Estado Reproductivo)
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.72,
              children: [
                _DatoFicha(
                  etiqueta: '🔥 Hierro (Propiedad)',
                  valor: a.hierro.isEmpty ? 'Sin especificar' : a.hierro,
                ),
                _DatoFicha(
                  etiqueta: '⚖️ Último Peso',
                  valor: '${a.ultimoPesoKg.toStringAsFixed(1)} kg',
                ),
                _DatoFicha(
                  etiqueta: '🎂 Fecha Nacimiento',
                  valor: a.fechaNacimiento ?? 'Sin registro',
                ),
                _DatoFicha(
                  etiqueta: '🎯 Propósito',
                  valor: a.proposito,
                ),
                _DatoFicha(
                  etiqueta: '🤰 Estado Reproductivo',
                  valor: !admitePrenez
                      ? 'No aplica'
                      : (a.estaPrenada
                          ? (a.diasPrenez != null
                              ? 'Preñada (${a.diasPrenez} d)'
                              : 'Sí (Gestante)')
                          : (a.diasVaciaPostParto != null
                              ? 'Vacía (${a.diasVaciaPostParto} d post-parto)'
                              : 'Vacía')),
                ),
                _DatoFicha(
                  etiqueta: '🏷️ Categoría',
                  valor: a.condicionFisiologica,
                ),
              ],
            ),

            if (a.estaPrenada &&
                (a.fechaUltimoServicio != null ||
                    a.numeroPadroteActual != null ||
                    a.nombreToroIaActual != null)) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: a.porParir240
                      ? AgroColors.warningBg
                      : AgroColors.successBg,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: a.porParir240
                        ? AgroColors.warningBorder
                        : AgroColors.successBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.porParir240
                          ? '🔔 Por parir (> 240 días de preñez)'
                          : '🤰 Detalle de Gestación Actual',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: a.porParir240
                            ? AgroColors.warningText
                            : AgroColors.successText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (a.fechaUltimoServicio != null)
                          'Salto/Inseminación: ${a.fechaUltimoServicio}',
                        if (a.tipoServicioActual != null) a.tipoServicioActual!,
                        if (a.numeroPadroteActual != null)
                          'Padrote: #${a.numeroPadroteActual}${a.nombrePadroteActual != null && a.nombrePadroteActual!.isNotEmpty ? ' (${a.nombrePadroteActual})' : ''}',
                        if (a.nombreToroIaActual != null)
                          'Toro de inseminación: ${a.nombreToroIaActual} (${a.codigoToroIaActual ?? ''})',
                      ].join(' • '),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AgroColors.textMain,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Árbol Genealógico por N° Identificador
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: AgroColors.bgApp,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AgroColors.borderSubtle, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '🧬 Genealogía (Por N° Identificador)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AgroColors.textMain,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _NodoGenealogia(
                          rol: '🐄 Madre',
                          numero: a.numeroMadre,
                          nombre: _hoja?.nombreMadre,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _NodoGenealogia(
                          rol: '🐂 Padre / Toro',
                          numero: a.numeroPadre,
                          nombre: _hoja?.nombrePadre,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Resumen de Historial Interactivo (Tocar cada categoría despliega sus eventos)
            const Text(
              '📋 Trazabilidad de Eventos (Toca para ver detalle)',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: AgroColors.textMain,
              ),
            ),
            const SizedBox(height: 8),
            if (_cargando)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              _ResumenEventosHoja(
                hoja: _hoja!,
                tabSeleccionada: _tabHistorialSeleccionado,
                onSeleccionarTab: (tab) {
                  setState(() {
                    _tabHistorialSeleccionado =
                        _tabHistorialSeleccionado == tab ? null : tab;
                  });
                },
              ),

            // Acción exclusiva del Administrador: Venta / Beneficio en Canal
            if (widget.vm.esAdmin) ...[
              const SizedBox(height: 22),
              const Divider(),
              const SizedBox(height: 10),
              if (a.enRetiroCarne)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AgroColors.dangerBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AgroColors.dangerBorder),
                  ),
                  child: Text(
                    '🚫 Venta en Canal bloqueada por inocuidad alimentaria hasta ${a.retiroCarneHasta}.',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AgroColors.dangerText,
                    ),
                  ),
                )
              else
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AgroColors.warningText,
                    side: const BorderSide(
                      color: AgroColors.warningBorder,
                      width: 1.8,
                    ),
                  ),
                  onPressed: () => _abrirDialogoVentaCanal(a),
                  icon: const Icon(Icons.sell_outlined),
                  label: const Text(
                    '🥩 Liquidar Venta en Canal y Liberar N° ID',
                  ),
                ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AgroColors.dangerText,
                  side: const BorderSide(
                    color: AgroColors.dangerBorder,
                    width: 1.6,
                  ),
                ),
                onPressed: () => _abrirDialogoFallecimiento(a),
                icon: const Icon(Icons.heart_broken_outlined),
                label: const Text(
                  '🪦 Registrar Fallecimiento / Baja por Muerte',
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _DatoFicha extends StatelessWidget {
  final String etiqueta;
  final String valor;

  const _DatoFicha({required this.etiqueta, required this.valor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AgroColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            etiqueta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.8,
              fontWeight: FontWeight.w700,
              color: AgroColors.textMuted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            valor,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
        ],
      ),
    );
  }
}

class _NodoGenealogia extends StatelessWidget {
  final String rol;
  final String? numero;
  final String? nombre;

  const _NodoGenealogia({
    required this.rol,
    this.numero,
    this.nombre,
  });

  @override
  Widget build(BuildContext context) {
    final tiene = numero != null && numero!.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AgroColors.borderMedium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rol,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AgroColors.textMuted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            tiene
                ? '#$numero${(nombre != null && nombre!.isNotEmpty) ? ' ($nombre)' : ''}'
                : 'Sin registro / Externa',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: tiene ? AgroColors.primaryDark : AgroColors.textDim,
            ),
          ),
        ],
      ),
    );
  }
}

class _ResumenEventosHoja extends StatelessWidget {
  final HojaVidaAnimal hoja;
  final String? tabSeleccionada;
  final ValueChanged<String> onSeleccionarTab;

  const _ResumenEventosHoja({
    required this.hoja,
    required this.tabSeleccionada,
    required this.onSeleccionarTab,
  });

  @override
  Widget build(BuildContext context) {
    final total = hoja.historialOrdenos.length +
        hoja.historialPesajes.length +
        hoja.historialSanitario.length +
        hoja.historialReproductivo.length;

    if (total == 0) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AgroColors.bgApp,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'Aún no se han registrado ordeños, pesajes o tratamientos para este ejemplar.',
          style: TextStyle(fontSize: 13, color: AgroColors.textMuted),
        ),
      );
    }

    final listaActiva = _eventosParaTab(tabSeleccionada);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _ContadorEventoChip(
              label: '🥛 Ordeños',
              count: hoja.historialOrdenos.length,
              activo: tabSeleccionada == 'ORDENOS',
              onTap: () => onSeleccionarTab('ORDENOS'),
            ),
            _ContadorEventoChip(
              label: '⚖️ Pesajes',
              count: hoja.historialPesajes.length,
              activo: tabSeleccionada == 'PESAJES',
              onTap: () => onSeleccionarTab('PESAJES'),
            ),
            _ContadorEventoChip(
              label: '🩺 Sanidad',
              count: hoja.historialSanitario.length,
              activo: tabSeleccionada == 'SANIDAD',
              onTap: () => onSeleccionarTab('SANIDAD'),
            ),
            _ContadorEventoChip(
              label: '🧬 Reproducción',
              count: hoja.historialReproductivo.length,
              activo: tabSeleccionada == 'REPRODUCCION',
              onTap: () => onSeleccionarTab('REPRODUCCION'),
            ),
          ],
        ),
        if (tabSeleccionada != null) ...[
          const SizedBox(height: 10),
          if (listaActiva.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AgroColors.bgApp,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Sin registros en esta categoría para este ejemplar.',
                style: TextStyle(fontSize: 12.8, color: AgroColors.textMuted),
              ),
            )
          else
            ...listaActiva.take(20).map(
                  (ev) => Container(
                    margin: const EdgeInsets.only(bottom: 7),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AgroColors.bgApp,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AgroColors.borderSubtle),
                    ),
                    child: _construirItemDetalle(tabSeleccionada!, ev),
                  ),
                ),
        ],
      ],
    );
  }

  List<Map<String, dynamic>> _eventosParaTab(String? tab) {
    switch (tab) {
      case 'ORDENOS':
        return hoja.historialOrdenos;
      case 'PESAJES':
        return hoja.historialPesajes;
      case 'SANIDAD':
        return hoja.historialSanitario;
      case 'REPRODUCCION':
        return hoja.historialReproductivo;
      default:
        return const [];
    }
  }

  Widget _construirItemDetalle(String tab, Map<String, dynamic> ev) {
    if (tab == 'ORDENOS') {
      final fecha = (ev['fecha_hora']?.toString() ?? '').replaceAll('T', ' ');
      final fechaCorta = fecha.length >= 16 ? fecha.substring(0, 16) : fecha;
      final litros = (ev['cantidad_litros'] as num?)?.toDouble() ?? 0.0;
      final jornada = ev['jornada']?.toString() ?? '';
      final descarte = ev['es_descarte'] == true || ev['es_descarte'] == 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '🥛 ${litros.toStringAsFixed(1)} L • $jornada${descarte ? ' (Descarte Retiro)' : ''}',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: descarte ? AgroColors.dangerText : AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            fechaCorta,
            style: const TextStyle(fontSize: 12, color: AgroColors.textMuted),
          ),
        ],
      );
    }
    if (tab == 'PESAJES') {
      final peso = (ev['peso_kg'] as num?)?.toDouble() ?? 0.0;
      final fecha = ev['fecha_pesaje']?.toString() ?? '';
      final gdp = (ev['gdp_kg_dia'] as num?)?.toDouble();
      final etapa = ev['condicion_fisiologica']?.toString();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '⚖️ ${peso.toStringAsFixed(1)} kg${gdp != null ? ' • GDP ${gdp >= 0 ? '+' : ''}${gdp.toStringAsFixed(3)} kg/d' : ''}',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$fecha${(etapa != null && etapa.isNotEmpty) ? ' • Etapa: $etapa' : ''}',
            style: const TextStyle(fontSize: 12, color: AgroColors.textMuted),
          ),
        ],
      );
    }
    if (tab == 'SANIDAD') {
      final prod = ev['producto_usado']?.toString() ?? 'Tratamiento';
      final tipo = ev['tipo_evento']?.toString() ?? '';
      final fecha = ev['fecha_aplicacion']?.toString() ?? '';
      final finLeche = ev['fecha_fin_retiro_leche']?.toString();
      final finCarne = ev['fecha_fin_retiro_carne']?.toString();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '🩺 $prod${tipo.isNotEmpty ? ' ($tipo)' : ''}',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AgroColors.textMain,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Aplicado: $fecha${(finLeche != null && finLeche.isNotEmpty) ? ' • Retiro L: $finLeche' : ''}${(finCarne != null && finCarne.isNotEmpty) ? ' • C: $finCarne' : ''}',
            style: const TextStyle(fontSize: 12, color: AgroColors.textMuted),
          ),
        ],
      );
    }
    // REPRODUCCION
    final tipo = ev['tipo_evento']?.toString() ?? 'Evento';
    final res = ev['resultado']?.toString() ?? '';
    final fecha = ev['fecha_evento']?.toString() ?? '';
    final srv = ev['tipo_servicio']?.toString();
    final fParto = ev['fecha_estimada_parto']?.toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '🧬 $tipo${(srv != null && srv.isNotEmpty) ? ' ($srv)' : ''} • $fecha',
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: AgroColors.textMain,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '$res${(fParto != null && fParto.isNotEmpty) ? ' • Parto est: $fParto' : ''}',
          style: const TextStyle(fontSize: 12, color: AgroColors.textMuted),
        ),
      ],
    );
  }
}

class _ContadorEventoChip extends StatelessWidget {
  final String label;
  final int count;
  final bool activo;
  final VoidCallback onTap;

  const _ContadorEventoChip({
    required this.label,
    required this.count,
    required this.activo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: activo ? AgroColors.primary : AgroColors.bgApp,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: activo ? AgroColors.primaryDark : AgroColors.borderMedium,
            width: activo ? 1.6 : 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$label: $count',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: activo ? Colors.white : AgroColors.textMain,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              activo ? Icons.expand_less : Icons.expand_more,
              size: 16,
              color: activo ? Colors.white : AgroColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
