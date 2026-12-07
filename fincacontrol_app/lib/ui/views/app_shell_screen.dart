import 'package:material_ui/material_ui.dart';

import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';
import 'admin_home_screen.dart';
import 'configuracion_screen.dart';
import 'ganado_censo_screen.dart';
import 'operador_home_screen.dart';
import 'ordeno_tanque_screen.dart';
import 'pesaje_carne_screen.dart';
import 'reproduccion_screen.dart';
import 'sanidad_screen.dart';
import 'usuarios_screen.dart';

class AppShellScreen extends StatefulWidget {
  final AppViewModel vm;
  const AppShellScreen({super.key, required this.vm});

  @override
  State<AppShellScreen> createState() => _AppShellScreenState();
}

class _AppShellScreenState extends State<AppShellScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  void _mostrarAvisoModuloSiguienteFase(String nombreModulo) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          '🚧 Módulo "$nombreModulo": programado para la siguiente entrega (Punto 5). Su backend /api/v1 ya está activo en SQLite Cloud.',
        ),
      ),
    );
  }

  Future<void> _confirmarCerrarSesion() async {
    final pendientes = widget.vm.colaPendienteCount;
    if (pendientes > 0) {
      final seguir = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('⚠️ Registros en Cola Offline'),
          content: Text(
            'Tienes $pendientes registro(s) pendientes en el buzón local del teléfono. Se conservarán guardados al cambiar de usuario. ¿Deseas cerrar sesión?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cerrar Sesión'),
            ),
          ],
        ),
      );
      if (seguir != true) return;
    }
    await widget.vm.cerrarSesion();
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final u = vm.usuarioActual!;
    final esAdmin = vm.esAdmin;

    Widget cuerpo;
    switch (vm.moduloActual) {
      case ModuloActivo.inicioAdmin:
        cuerpo = AdminHomeScreen(
          vm: vm,
          onModuloPendiente: _mostrarAvisoModuloSiguienteFase,
        );
      case ModuloActivo.terminalOperador:
        cuerpo = OperadorHomeScreen(
          vm: vm,
          onModuloPendiente: _mostrarAvisoModuloSiguienteFase,
        );
      case ModuloActivo.ganadoCenso:
        cuerpo = GanadoCensoScreen(vm: vm);
      case ModuloActivo.sanidadRetiros:
        cuerpo = SanidadScreen(vm: vm);
      case ModuloActivo.ordenoTanque:
        cuerpo = OrdenoTanqueScreen(vm: vm);
      case ModuloActivo.pesajeCarne:
        cuerpo = PesajeCarneScreen(vm: vm);
      case ModuloActivo.reproduccionPartos:
        cuerpo = ReproduccionScreen(vm: vm);
      case ModuloActivo.usuariosRoles:
        cuerpo = UsuariosScreen(vm: vm);
      case ModuloActivo.configuracionFinca:
        cuerpo = ConfiguracionScreen(vm: vm);
    }

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AgroColors.bgApp,
      drawer: _SideNavDrawer(
        vm: vm,
        onModuloPendiente: _mostrarAvisoModuloSiguienteFase,
        onLogout: _confirmarCerrarSesion,
      ),
      body: Column(
        children: [
          // Cabecera Curva Android con Botón de Panel Lateral ☰
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AgroColors.primaryDark, AgroColors.primary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x300B3B24),
                  blurRadius: 14,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: Row(
                  children: [
                    // Botón Hamburguesa ☰ (Panel Lateral Izquierdo)
                    InkWell(
                      onTap: () => _scaffoldKey.currentState?.openDrawer(),
                      borderRadius: BorderRadius.circular(13),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.menu_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'FincaControl',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            vm.configuracion.nombreFinca,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Píldora interactiva En Línea / Sin Señal
                    InkWell(
                      onTap: () async {
                        final msg = await vm.alternarConectividad();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(msg)));
                        }
                      },
                      borderRadius: BorderRadius.circular(99),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: vm.enLinea
                              ? Colors.white.withValues(alpha: 0.18)
                              : AgroColors.warningBg,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: vm.enLinea
                                ? Colors.white.withValues(alpha: 0.3)
                                : AgroColors.warningBorder,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: vm.enLinea
                                    ? const Color(0xFF4ADE80)
                                    : const Color(0xFFD97706),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              vm.enLinea
                                  ? 'En Línea'
                                  : (vm.colaPendienteCount > 0
                                      ? 'Local (${vm.colaPendienteCount})'
                                      : 'Modo Local'),
                              style: TextStyle(
                                color: vm.enLinea
                                    ? Colors.white
                                    : AgroColors.warningText,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Indicador de Usuario Activo
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: esAdmin ? Colors.white : AgroColors.warningBg,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${esAdmin ? '👨‍💼' : '👷'} ${u.nombreCorto}',
                        style: TextStyle(
                          color: esAdmin
                              ? AgroColors.primaryDark
                              : AgroColors.warningText,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Aviso contextual cuando opera en Modo Local / Sin Señal
          if (!vm.enLinea)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AgroColors.warningBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AgroColors.warningBorder, width: 1.5),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      vm.colaPendienteCount > 0
                          ? '📱 Modo Local activo: ${vm.colaPendienteCount} cambio(s) guardados en el teléfono listos para sincronizar.'
                          : '📱 Modo Local activo: trabajando sin internet; todo se sincronizará al detectar red.',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AgroColors.warningText,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      final msg = await vm.alternarConectividad();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(msg)));
                      }
                    },
                    child: const Text(
                      'Sincronizar',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),

          Expanded(child: cuerpo),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        selectedIndex: _calcularIndiceBottomNav(vm),
        onDestinationSelected: (idx) {
          if (idx == 0) {
            vm.navegarA(
              esAdmin
                  ? ModuloActivo.inicioAdmin
                  : ModuloActivo.terminalOperador,
            );
          } else if (idx == 1) {
            vm.navegarA(ModuloActivo.ganadoCenso);
          } else if (idx == 2) {
            vm.navegarA(ModuloActivo.ordenoTanque);
          } else if (idx == 3) {
            vm.navegarA(ModuloActivo.sanidadRetiros);
          }
        },
        destinations: [
          NavigationDestination(
            icon: Text(
              esAdmin ? '📊' : '📱',
              style: const TextStyle(fontSize: 20),
            ),
            label: esAdmin ? 'Inicio' : 'Terminal',
          ),
          NavigationDestination(
            icon: const Text('🐄', style: TextStyle(fontSize: 20)),
            label: esAdmin ? 'Ganado' : 'Padrón',
          ),
          const NavigationDestination(
            icon: Text('🥛', style: TextStyle(fontSize: 20)),
            label: 'Leche',
          ),
          const NavigationDestination(
            icon: Text('🩺', style: TextStyle(fontSize: 20)),
            label: 'Sanidad',
          ),
        ],
      ),
    );
  }

  int _calcularIndiceBottomNav(AppViewModel vm) {
    switch (vm.moduloActual) {
      case ModuloActivo.inicioAdmin:
      case ModuloActivo.terminalOperador:
      case ModuloActivo.pesajeCarne:
      case ModuloActivo.reproduccionPartos:
      case ModuloActivo.usuariosRoles:
      case ModuloActivo.configuracionFinca:
        return 0;
      case ModuloActivo.ganadoCenso:
        return 1;
      case ModuloActivo.ordenoTanque:
        return 2;
      case ModuloActivo.sanidadRetiros:
        return 3;
    }
  }
}

class _SideNavDrawer extends StatelessWidget {
  final AppViewModel vm;
  final void Function(String) onModuloPendiente;
  final VoidCallback onLogout;

  const _SideNavDrawer({
    required this.vm,
    required this.onModuloPendiente,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final u = vm.usuarioActual!;
    final esAdmin = vm.esAdmin;

    return Drawer(
      backgroundColor: Colors.white,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 48, 20, 20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AgroColors.primaryDark, AgroColors.primary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    esAdmin ? '👨‍💼' : '👷',
                    style: const TextStyle(fontSize: 28),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  u.nombreCompleto,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${u.cargoFinca} • @${u.identificadorAcceso}',
                  style: const TextStyle(
                    color: AgroColors.primaryLight,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '🏡 ${vm.configuracion.nombreFinca}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 4, 12, 6),
                  child: Text(
                    'MÓDULOS ACTIVOS EN ESTA ENTREGA',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AgroColors.textDim,
                    ),
                  ),
                ),
                if (esAdmin) ...[
                  _DrawerTile(
                    titulo: '📊 Inicio (Resumen Admin)',
                    activo: vm.moduloActual == ModuloActivo.inicioAdmin,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.inicioAdmin);
                    },
                  ),
                  _DrawerTile(
                    titulo: '🐄 Ganado (Censo y Canal)',
                    activo: vm.moduloActual == ModuloActivo.ganadoCenso,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.ganadoCenso);
                    },
                  ),
                  _DrawerTile(
                    titulo: '🥛 Ordeño y Tanque',
                    activo: vm.moduloActual == ModuloActivo.ordenoTanque,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.ordenoTanque);
                    },
                  ),
                  _DrawerTile(
                    titulo: '⚖️ Carne y Pesaje (GDP)',
                    activo: vm.moduloActual == ModuloActivo.pesajeCarne,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.pesajeCarne);
                    },
                  ),
                  _DrawerTile(
                    titulo: '🩺 Sanidad y Retiro',
                    activo: vm.moduloActual == ModuloActivo.sanidadRetiros,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.sanidadRetiros);
                    },
                  ),
                  _DrawerTile(
                    titulo: '🧬 Reproducción y Partos',
                    activo: vm.moduloActual == ModuloActivo.reproduccionPartos,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.reproduccionPartos);
                    },
                  ),
                  _DrawerTile(
                    titulo: '👥 Usuarios y Roles',
                    activo: vm.moduloActual == ModuloActivo.usuariosRoles,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.usuariosRoles);
                    },
                  ),
                  _DrawerTile(
                    titulo: '⚙️ Configuración de Finca',
                    activo: vm.moduloActual == ModuloActivo.configuracionFinca,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.configuracionFinca);
                    },
                  ),
                ] else ...[
                  _DrawerTile(
                    titulo: '📱 Terminal de Campo',
                    activo: vm.moduloActual == ModuloActivo.terminalOperador,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.terminalOperador);
                    },
                  ),
                  _DrawerTile(
                    titulo: '🐄 Padrón de Ganado',
                    activo: vm.moduloActual == ModuloActivo.ganadoCenso,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.ganadoCenso);
                    },
                  ),
                  _DrawerTile(
                    titulo: '🥛 Ordeño Diario',
                    activo: vm.moduloActual == ModuloActivo.ordenoTanque,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.ordenoTanque);
                    },
                  ),
                  _DrawerTile(
                    titulo: '⚖️ Pesaje en Manga (GDP)',
                    activo: vm.moduloActual == ModuloActivo.pesajeCarne,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.pesajeCarne);
                    },
                  ),
                  _DrawerTile(
                    titulo: '🩺 Sanidad y Retiro',
                    activo: vm.moduloActual == ModuloActivo.sanidadRetiros,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.sanidadRetiros);
                    },
                  ),
                  _DrawerTile(
                    titulo: '🧬 Reproducción y Partos',
                    activo: vm.moduloActual == ModuloActivo.reproduccionPartos,
                    onTap: () {
                      Navigator.pop(context);
                      vm.navegarA(ModuloActivo.reproduccionPartos);
                    },
                  ),
                ],
                if (esAdmin) ...[
                  const Divider(height: 24),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: Text(
                      'PRÓXIMO MÓDULO (SPRINT 5)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textDim,
                      ),
                    ),
                  ),
                  _DrawerTile(
                    titulo: '💰 Caja, Costos y Auditoría',
                    activo: false,
                    pendiente: true,
                    onTap: () {
                      Navigator.pop(context);
                      onModuloPendiente('Caja, Costos e Historial');
                    },
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AgroColors.dangerText,
                side: const BorderSide(color: Color(0xFFF87171), width: 1.5),
              ),
              onPressed: () {
                Navigator.pop(context);
                onLogout();
              },
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Cerrar Sesión / Cambiar Usuario'),
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  final String titulo;
  final bool activo;
  final bool pendiente;
  final VoidCallback onTap;

  const _DrawerTile({
    required this.titulo,
    required this.activo,
    this.pendiente = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        tileColor: activo ? AgroColors.primaryLight : Colors.transparent,
        title: Text(
          titulo,
          style: TextStyle(
            fontSize: 15,
            fontWeight: activo ? FontWeight.w800 : FontWeight.w600,
            color: pendiente
                ? AgroColors.textDim
                : (activo ? AgroColors.primaryDark : AgroColors.textMain),
          ),
        ),
        trailing: pendiente
            ? const Text(
                'Próx.',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AgroColors.textDim,
                ),
              )
            : const Icon(Icons.chevron_right, size: 18),
      ),
    );
  }
}
