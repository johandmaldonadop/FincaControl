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
    final textoPrenez =
        !admitePrenez ? 'No aplica' : (a.estaPrenada ? 'Sí (Gestante)' : 'Vacía');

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
                        a.nombreAlias,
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

            // Ficha Técnica 2x2 (Hierro vs. Peso vs. Propósito vs. Preñez)
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.05,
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
                  etiqueta: '🎯 Propósito',
                  valor: a.proposito,
                ),
                _DatoFicha(
                  etiqueta: '🤰 ¿Está Preñada?',
                  valor: textoPrenez,
                ),
              ],
            ),

            const SizedBox(height: 18),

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

            // Resumen de Historial
            const Text(
              '📋 Trazabilidad de Eventos',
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
              _ResumenEventosHoja(hoja: _hoja!),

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
  const _ResumenEventosHoja({required this.hoja});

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

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _ContadorEventoChip('🥛 Ordeños', hoja.historialOrdenos.length),
        _ContadorEventoChip('⚖️ Pesajes', hoja.historialPesajes.length),
        _ContadorEventoChip('🩺 Sanidad', hoja.historialSanitario.length),
        _ContadorEventoChip('🧬 Reproducción', hoja.historialReproductivo.length),
      ],
    );
  }
}

class _ContadorEventoChip extends StatelessWidget {
  final String label;
  final int count;
  const _ContadorEventoChip(this.label, this.count);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AgroColors.bgApp,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AgroColors.borderSubtle),
      ),
      child: Text(
        '$label: $count',
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AgroColors.textMain,
        ),
      ),
    );
  }
}
