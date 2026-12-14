import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_models.dart';
import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

class AuditoriaScreen extends StatefulWidget {
  final AppViewModel vm;
  const AuditoriaScreen({super.key, required this.vm});

  @override
  State<AuditoriaScreen> createState() => _AuditoriaScreenState();
}

class _AuditoriaScreenState extends State<AuditoriaScreen> {
  final _searchCtrl = TextEditingController();
  String _filtroRol = 'TODOS';
  String _filtroOrigen = 'TODOS';
  String _filtroModulo = 'TODOS';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final todos = vm.historialAuditoria;

    final modulosDisponibles = <String>{
      'TODOS',
      ...todos.map((e) => e.modulo).where((m) => m.isNotEmpty),
    }.toList();

    final q = _searchCtrl.text.trim().toLowerCase();
    final filtrados = todos.where((item) {
      if (_filtroRol != 'TODOS' && item.rolMomento != _filtroRol) return false;
      if (_filtroOrigen != 'TODOS' &&
          item.origenConectividad != _filtroOrigen) {
        return false;
      }
      if (_filtroModulo != 'TODOS' && item.modulo != _filtroModulo) {
        return false;
      }
      if (q.isNotEmpty) {
        final match = item.nombreUsuario.toLowerCase().contains(q) ||
            item.tipoAccion.toLowerCase().contains(q) ||
            item.modulo.toLowerCase().contains(q) ||
            item.resumenDatos.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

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
                      '📜 Historial de Auditoría',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AgroColors.textMain,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Bitácora inmutable (solo lectura) de acciones por usuario, rol y conectividad',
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
                  color: AgroColors.tankBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AgroColors.tankBorder),
                ),
                child: const Text(
                  '🔒 Append-Only',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AgroColors.tankText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Filtros de auditoría
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AgroColors.borderMedium, width: 1.4),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Buscar por usuario, acción, módulo o dato...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: modulosDisponibles.contains(_filtroModulo)
                      ? _filtroModulo
                      : 'TODOS',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Filtrar por Módulo',
                  ),
                  items: modulosDisponibles
                      .map(
                        (m) => DropdownMenuItem<String>(
                          value: m,
                          child: Text(m == 'TODOS' ? 'Todos los módulos' : m),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _filtroModulo = v);
                  },
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('Todos Roles'),
                      selected: _filtroRol == 'TODOS',
                      onSelected: (_) => setState(() => _filtroRol = 'TODOS'),
                    ),
                    ChoiceChip(
                      label: const Text('👨‍💼 Admin'),
                      selected: _filtroRol == 'ADMINISTRADOR',
                      onSelected: (_) =>
                          setState(() => _filtroRol = 'ADMINISTRADOR'),
                    ),
                    ChoiceChip(
                      label: const Text('👷 Operador'),
                      selected: _filtroRol == 'OPERADOR',
                      onSelected: (_) =>
                          setState(() => _filtroRol = 'OPERADOR'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('Todo Origen'),
                      selected: _filtroOrigen == 'TODOS',
                      onSelected: (_) =>
                          setState(() => _filtroOrigen = 'TODOS'),
                    ),
                    ChoiceChip(
                      label: const Text('🟢 En Línea'),
                      selected: _filtroOrigen == 'ONLINE_DIRECTO',
                      onSelected: (_) =>
                          setState(() => _filtroOrigen = 'ONLINE_DIRECTO'),
                    ),
                    ChoiceChip(
                      label: const Text('🟠 Offline Sync'),
                      selected: _filtroOrigen == 'OFFLINE_SINCRONIZADO',
                      onSelected: (_) => setState(
                        () => _filtroOrigen = 'OFFLINE_SINCRONIZADO',
                      ),
                    ),
                    ChoiceChip(
                      label: const Text('⏳ Pendiente'),
                      selected: _filtroOrigen == 'LOCAL_PENDIENTE',
                      onSelected: (_) =>
                          setState(() => _filtroOrigen = 'LOCAL_PENDIENTE'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          Text(
            'Mostrando ${filtrados.length} de ${todos.length} evento(s) registrados',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AgroColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),

          if (filtrados.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AgroColors.borderSubtle),
              ),
              child: const Text(
                'No hay registros de auditoría para los filtros seleccionados.',
                style: TextStyle(color: AgroColors.textMuted),
              ),
            )
          else
            ...filtrados.map((item) => _AuditEventCard(item: item)),
        ],
      ),
    );
  }
}

class _AuditEventCard extends StatelessWidget {
  final RegistroAuditoriaItem item;
  const _AuditEventCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final esAdmin = item.rolMomento == 'ADMINISTRADOR';
    final (origenLabel, origenBg, origenFg) = switch (item.origenConectividad) {
      'ONLINE_DIRECTO' => (
          '🟢 En Línea',
          AgroColors.successBg,
          AgroColors.successText,
        ),
      'OFFLINE_SINCRONIZADO' => (
          '🟠 Offline Sync',
          AgroColors.warningBg,
          AgroColors.warningText,
        ),
      _ => (
          '⏳ Cola Local FIFO',
          AgroColors.warningBg,
          AgroColors.warningText,
        ),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AgroColors.borderMedium, width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item.modulo} • ${item.tipoAccion}',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AgroColors.textMain,
                  ),
                ),
              ),
              Text(
                item.fechaHoraLegible,
                style: const TextStyle(
                  fontSize: 11.8,
                  fontWeight: FontWeight.w700,
                  color: AgroColors.textDim,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: esAdmin ? AgroColors.primaryLight : AgroColors.bgApp,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  '${esAdmin ? "👨‍💼" : "👷"} ${item.nombreUsuario} (${esAdmin ? "Admin" : "Operador"})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color:
                        esAdmin ? AgroColors.primaryDark : AgroColors.textMain,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: origenBg,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  origenLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: origenFg,
                  ),
                ),
              ),
            ],
          ),
          if (item.resumenDatos.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              item.resumenDatos,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: AgroColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
