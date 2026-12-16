import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

class AdminHomeScreen extends StatelessWidget {
  final AppViewModel vm;
  final void Function(String nombreModulo) onModuloPendiente;

  const AdminHomeScreen({
    super.key,
    required this.vm,
    required this.onModuloPendiente,
  });

  @override
  Widget build(BuildContext context) {
    final res = vm.resumenAdmin;
    final lecheTanque = res?.lecheEnTanqueLitros ?? 0.0;
    final ordenadoHoy = res?.ordenadoHoyLitros ?? 0.0;
    final rebanoTotal = res?.rebanoActivoTotal ?? vm.repo.listaPadronMemoria.length;
    final prenadas = res?.hembrasPrenadas ?? 0;
    final enCanal = res?.beneficiadosEnCanal ?? 0;
    final enRetiro = res?.animalesEnRetiroSanitario ?? 0;
    final utilidad = res?.utilidadEnCajaUsd ?? 0.0;
    final alertas = res?.alertas ?? const <AlertaPrioritaria>[];

    return LayoutBuilder(
      builder: (context, constraints) {
        final esPantallaAncha = constraints.maxWidth >= 720;
        final colsKpi = esPantallaAncha ? 4 : 2;
        final colsQuick = esPantallaAncha ? 4 : 2;

        return RefreshIndicator(
          onRefresh: vm.refrescarVistaActual,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
            children: [
              // 1. Estado Actual de la Finca (Lo primero que se ve en Inicio Admin)
              const Text(
                '📊 Estado Actual de la Finca',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                vm.enLinea
                    ? 'Indicadores sincronizados con la Base de Datos'
                    : 'Indicadores en Modo Local (se sincronizan al detectar internet)',
                style: const TextStyle(fontSize: 14, color: AgroColors.textMuted),
              ),
              const SizedBox(height: 12),

              GridView.count(
                crossAxisCount: colsKpi,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: esPantallaAncha ? 1.65 : 1.38,
                children: [
                  _KpiCard(
                    label: '🥛 Leche en Tanque',
                    value: '${lecheTanque.toStringAsFixed(1)} L',
                    meta: 'Ordeñado hoy: ${ordenadoHoy.toStringAsFixed(1)} L',
                    bgColor: AgroColors.tankBg,
                    borderColor: AgroColors.tankBorder,
                    valueColor: AgroColors.tankText,
                    onTap: () => vm.navegarA(ModuloActivo.ordenoTanque),
                  ),
                  _KpiCard(
                    label: '🐄 Rebaño Activo',
                    value: '$rebanoTotal reses',
                    meta: '$prenadas preñadas • $enCanal en canal',
                    bgColor: Colors.white,
                    borderColor: AgroColors.borderSubtle,
                    valueColor: AgroColors.textMain,
                    onTap: () => vm.navegarA(ModuloActivo.ganadoCenso),
                  ),
                  _KpiCard(
                    label: '🚨 En Retiro Sanitario',
                    value: '$enRetiro Vaca(s)',
                    meta: 'Leche/Carne Bloqueada',
                    bgColor: const Color(0xFFFEF8F8),
                    borderColor: AgroColors.dangerBorder,
                    valueColor: AgroColors.dangerText,
                    onTap: () => vm.navegarA(ModuloActivo.sanidadRetiros),
                  ),
                  _KpiCard(
                    label: '💰 Utilidad en Caja',
                    value: '\$ ${utilidad.toStringAsFixed(2)}',
                    meta: 'Balance actualizado',
                    bgColor: const Color(0xFFF6FCF7),
                    borderColor: AgroColors.successBorder,
                    valueColor: AgroColors.successText,
                    onTap: () => vm.navegarA(ModuloActivo.finanzasCaja),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // 2. Botones Grandes de Acceso Rápido a Módulos
              const Text(
                '⚡ Módulos de Gestión de la Finca',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'Selecciona la operación que deseas realizar',
                style: TextStyle(fontSize: 14, color: AgroColors.textMuted),
              ),
              const SizedBox(height: 12),

              GridView.count(
                crossAxisCount: colsQuick,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: esPantallaAncha ? 1.45 : 1.18,
                children: [
                  _QuickModuleTile(
                    emoji: '🐄',
                    titulo: 'Ganado (Censo)',
                    subtitulo: 'Padrón, hoja de vida y venta en canal',
                    iconBg: AgroColors.primaryLight,
                    iconBorder: AgroColors.primaryBorder,
                    activoEnEntrega: true,
                    onTap: () => vm.navegarA(ModuloActivo.ganadoCenso),
                  ),
                  _QuickModuleTile(
                    emoji: '👥',
                    titulo: 'Usuarios y Roles',
                    subtitulo: 'Crear trabajadores, cargos y accesos',
                    iconBg: const Color(0xFFEFF6FF),
                    iconBorder: const Color(0xFFBFDBFE),
                    activoEnEntrega: true,
                    onTap: () => vm.navegarA(ModuloActivo.usuariosRoles),
                  ),
                  _QuickModuleTile(
                    emoji: '⚙️',
                    titulo: 'Configuración',
                    subtitulo: 'Hierro de la finca, razas y precios',
                    iconBg: AgroColors.primaryLight,
                    iconBorder: AgroColors.primaryBorder,
                    activoEnEntrega: true,
                    onTap: () => vm.navegarA(ModuloActivo.configuracionFinca),
                  ),
                  _QuickModuleTile(
                    emoji: '🥛',
                    titulo: 'Ordeño y Tanque',
                    subtitulo: 'Registrar litros diarios y enfriamiento',
                    iconBg: const Color(0xFFEFF6FF),
                    iconBorder: const Color(0xFFBFDBFE),
                    activoEnEntrega: true,
                    onTap: () => vm.navegarA(ModuloActivo.ordenoTanque),
                  ),
                  _QuickModuleTile(
                    emoji: '⚖️',
                    titulo: 'Carne y Pesaje',
                    subtitulo: 'Pesar ganado en manga y medir GDP',
                    iconBg: AgroColors.warningBg,
                    iconBorder: AgroColors.warningBorder,
                    activoEnEntrega: true,
                    onTap: () => vm.navegarA(ModuloActivo.pesajeCarne),
                  ),
                  _QuickModuleTile(
                    emoji: '🩺',
                    titulo: 'Sanidad y Retiro',
                    subtitulo: 'Vacunas, tratamientos y cuarentena',
                    iconBg: AgroColors.dangerBg,
                    iconBorder: AgroColors.dangerBorder,
                    activoEnEntrega: true,
                    onTap: () => vm.navegarA(ModuloActivo.sanidadRetiros),
                  ),
                  _QuickModuleTile(
                    emoji: '🧬',
                    titulo: 'Reproducción',
                    subtitulo: 'Montas, preñez, secado y partos',
                    iconBg: AgroColors.primaryLight,
                    iconBorder: AgroColors.primaryBorder,
                    activoEnEntrega: true,
                    onTap: () => vm.navegarA(ModuloActivo.reproduccionPartos),
                  ),
                  _QuickModuleTile(
                    emoji: '💰',
                    titulo: 'Caja y Costos',
                    subtitulo: 'Ingresos, gastos y costo \$/L',
                    iconBg: AgroColors.warningBg,
                    iconBorder: AgroColors.warningBorder,
                    activoEnEntrega: true,
                    onTap: () => vm.navegarA(ModuloActivo.finanzasCaja),
                  ),
                  _QuickModuleTile(
                    emoji: '📜',
                    titulo: 'Auditoría',
                    subtitulo: 'Historial inmutable de acciones',
                    iconBg: AgroColors.tankBg,
                    iconBorder: AgroColors.tankBorder,
                    activoEnEntrega: true,
                    onTap: () => vm.navegarA(ModuloActivo.auditoriaHistorial),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // 3. Alertas Prioritarias de Manejo
              const Text(
                '🔔 Alertas Prioritarias de Manejo',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AgroColors.textMain,
                ),
              ),
              const SizedBox(height: 10),
              if (alertas.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AgroColors.borderSubtle),
                  ),
                  child: const Text(
                    '✅ Sin alertas sanitarias o de secado pendientes en este momento.',
                    style: TextStyle(fontSize: 14.5, color: AgroColors.textMuted),
                  ),
                )
              else
                ...alertas.map(
                  (a) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _AlertBannerCard(alerta: a),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String meta;
  final Color bgColor;
  final Color borderColor;
  final Color valueColor;
  final VoidCallback onTap;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.meta,
    required this.bgColor,
    required this.borderColor,
    required this.valueColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AgroColors.textMuted,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    color: valueColor,
                  ),
                ),
              ),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AgroColors.textDim,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickModuleTile extends StatelessWidget {
  final String emoji;
  final String titulo;
  final String subtitulo;
  final Color iconBg;
  final Color iconBorder;
  final bool activoEnEntrega;
  final VoidCallback onTap;

  const _QuickModuleTile({
    required this.emoji,
    required this.titulo,
    required this.subtitulo,
    required this.iconBg,
    required this.iconBorder,
    this.activoEnEntrega = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: activoEnEntrega
                  ? AgroColors.primaryBorder
                  : AgroColors.borderSubtle,
              width: 1.8,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: iconBorder, width: 1.4),
                    ),
                    alignment: Alignment.center,
                    child: Text(emoji, style: const TextStyle(fontSize: 22)),
                  ),
                  if (activoEnEntrega)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AgroColors.successBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Activo',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: AgroColors.successText,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AgroColors.textMain,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitulo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AgroColors.textMuted,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlertBannerCard extends StatelessWidget {
  final AlertaPrioritaria alerta;
  const _AlertBannerCard({required this.alerta});

  @override
  Widget build(BuildContext context) {
    final accentColor =
        alerta.esCritica ? const Color(0xFFDC2626) : const Color(0xFFD97706);
    final borderSideColor =
        alerta.esCritica ? AgroColors.dangerBorder : AgroColors.warningBorder;
    final badgeBg =
        alerta.esCritica ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7);
    final badgeText =
        alerta.esCritica ? AgroColors.dangerText : AgroColors.warningText;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderSideColor, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 5,
            height: 64,
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        alerta.esCritica
                            ? 'RETIRO SANITARIO ACTIVO'
                            : 'SECADO PROGRAMADO (~60 DÍAS)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: badgeText,
                        ),
                      ),
                    ),
                    Text(
                      alerta.etiquetaDerecha,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AgroColors.textDim,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  alerta.titulo,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AgroColors.textMain,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  alerta.descripcion,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AgroColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
