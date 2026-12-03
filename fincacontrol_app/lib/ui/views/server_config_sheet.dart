import 'package:material_ui/material_ui.dart';

import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

void mostrarHojaConexionServidor(BuildContext context, AppViewModel vm) {
  final urlCtrl = TextEditingController(text: vm.urlServidor);
  bool? saludOk;
  bool probando = false;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.viewInsetsOf(ctx).bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '⚙️ Dirección del Servidor de Sincronización',
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    color: AgroColors.textMain,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Ajuste técnico opcional para conectar con el servidor de base de datos:',
                  style: TextStyle(fontSize: 13.5, color: AgroColors.textMuted),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      label: const Text('Emulador Android (10.0.2.2)'),
                      onPressed: () => setModalState(() {
                        urlCtrl.text = 'http://10.0.2.2:8000';
                      }),
                    ),
                    ActionChip(
                      label: const Text('Red Wi-Fi Local (192.168.1.101)'),
                      onPressed: () => setModalState(() {
                        urlCtrl.text = 'http://192.168.1.101:8000';
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'URL del Servidor API',
                    hintText: 'https://tu-servidor.com o http://192.168.1.101:8000',
                  ),
                ),
                if (saludOk != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    saludOk!
                        ? '✅ Conexión exitosa con el servidor de Base de Datos.'
                        : '🟠 Sin respuesta en este momento. La app seguirá funcionando en Modo Local y sincronizará cuando esté disponible.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: saludOk!
                          ? AgroColors.successText
                          : AgroColors.warningText,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: probando
                            ? null
                            : () async {
                                setModalState(() => probando = true);
                                await vm.actualizarUrlServidor(urlCtrl.text);
                                final ok = await vm.repo.api
                                    .verificarSaludServidor();
                                setModalState(() {
                                  saludOk = ok;
                                  probando = false;
                                });
                              },
                        child: Text(probando ? 'Probando...' : 'Probar Conexión'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          await vm.actualizarUrlServidor(urlCtrl.text);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text('Guardar'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
