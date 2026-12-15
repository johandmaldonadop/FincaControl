import 'package:material_ui/material_ui.dart';

import '../core/agro_theme.dart';
import '../view_models/app_view_model.dart';

Future<void> mostrarHojaActivarNube(
  BuildContext context,
  AppViewModel vm,
) async {
  final nombreCtrl = TextEditingController();
  final cedulaCtrl = TextEditingController();
  final cargoCtrl = TextEditingController(text: 'Propietario / Administrador');
  final loginCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();

  bool ocultarPass = true;
  bool verificandoLogin = false;
  bool? loginDisponible;
  String? msgDisponibilidad;
  String? errorLocal;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModal) {
          Future<bool> comprobarUsuario() async {
            final clean =
                loginCtrl.text.trim().toLowerCase().replaceAll(' ', '');
            if (clean.length < 3) {
              setModal(() {
                loginDisponible = false;
                msgDisponibilidad =
                    'El usuario debe tener al menos 3 caracteres sin espacios.';
              });
              return false;
            }
            setModal(() {
              verificandoLogin = true;
              errorLocal = null;
            });
            final (disp, msg) =
                await vm.verificarDisponibilidadUsuarioNube(clean);
            if (!ctx.mounted) return false;
            setModal(() {
              verificandoLogin = false;
              loginDisponible = disp;
              msgDisponibilidad = msg;
            });
            return disp;
          }

          Future<void> guardarYSubir() async {
            final nombre = nombreCtrl.text.trim();
            final login =
                loginCtrl.text.trim().toLowerCase().replaceAll(' ', '');
            final pass = passCtrl.text.trim();
            final confirm = confirmCtrl.text.trim();

            if (nombre.isEmpty || login.isEmpty || pass.isEmpty) {
              setModal(() {
                errorLocal =
                    'Completa tu nombre, usuario único y contraseña para activar la nube.';
              });
              return;
            }
            if (login.length < 3) {
              setModal(() {
                errorLocal =
                    'El nombre de usuario debe tener al menos 3 caracteres.';
              });
              return;
            }
            if (pass.length < 4) {
              setModal(() {
                errorLocal =
                    'La contraseña o PIN debe tener al menos 4 caracteres.';
              });
              return;
            }
            if (pass != confirm) {
              setModal(() {
                errorLocal = 'Las contraseñas no coinciden.';
              });
              return;
            }

            setModal(() => errorLocal = null);
            final (ok, subidos) = await vm.activarNubeDesdeModoLocal(
              nombreCompleto: nombre,
              cedulaTelefono: cedulaCtrl.text.trim(),
              cargoFinca: cargoCtrl.text.trim(),
              identificadorAcceso: login,
              credencial: pass,
            );

            if (!ctx.mounted) return;
            if (ok) {
              Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      subidos > 0
                          ? '☁️ Cuenta @$login creada en la Nube. $subidos registro(s) locales de tu finca fueron respaldados.'
                          : '☁️ Cuenta @$login creada y finca respaldada en la Nube.',
                    ),
                  ),
                );
              }
            } else {
              setModal(() {
                errorLocal = vm.mensajeError ??
                    'No se pudo activar la cuenta en la nube.';
              });
            }
          }

          final pendientes = vm.colaPendienteCount;

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 18,
              bottom: MediaQuery.viewInsetsOf(ctx).bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '☁️ Crear Cuenta y Pasar a la Nube',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AgroColors.textMain,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pendientes > 0
                        ? 'Requiere conexión a internet. Verificaremos que tu @usuario no exista en ninguna otra finca y subiremos tus datos junto con $pendientes registro(s) guardados en este teléfono.'
                        : 'Requiere conexión a internet. Verificaremos que tu @usuario sea único y respaldaremos "${vm.configuracion.nombreFinca}" en la nube sin sobrescribir otras cuentas.',
                    style: const TextStyle(
                      fontSize: 13.3,
                      color: AgroColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (errorLocal != null) ...[
                    Container(
                      padding: const EdgeInsets.all(11),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AgroColors.dangerBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AgroColors.dangerBorder),
                      ),
                      child: Text(
                        '⚠️ $errorLocal',
                        style: const TextStyle(
                          color: AgroColors.dangerText,
                          fontSize: 12.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  TextField(
                    controller: nombreCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Tu Nombre Completo *',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: cedulaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Cédula o Teléfono (Opcional)',
                      prefixIcon: Icon(Icons.phone_android_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: cargoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Cargo en la Finca *',
                      prefixIcon: Icon(Icons.work_outline),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: loginCtrl,
                    autocorrect: false,
                    onChanged: (_) {
                      if (loginDisponible != null ||
                          msgDisponibilidad != null) {
                        setModal(() {
                          loginDisponible = null;
                          msgDisponibilidad = null;
                        });
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Elige tu Usuario Único *',
                      helperText: 'Sin espacios (ej. jose_finca)',
                      prefixIcon: const Icon(Icons.alternate_email),
                      suffixIcon: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed:
                              verificandoLogin ? null : comprobarUsuario,
                          child: verificandoLogin
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Text(
                                  'Verificar',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                        ),
                      ),
                    ),
                  ),
                  if (msgDisponibilidad != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: loginDisponible == true
                            ? AgroColors.successBg
                            : AgroColors.dangerBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: loginDisponible == true
                              ? AgroColors.primaryBorder
                              : AgroColors.dangerBorder,
                        ),
                      ),
                      child: Text(
                        loginDisponible == true
                            ? '✅ $msgDisponibilidad'
                            : '🚫 $msgDisponibilidad',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: loginDisponible == true
                              ? AgroColors.successText
                              : AgroColors.dangerText,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: passCtrl,
                    obscureText: ocultarPass,
                    decoration: InputDecoration(
                      labelText: 'Contraseña o PIN *',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setModal(() => ocultarPass = !ocultarPass),
                        icon: Icon(
                          ocultarPass
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: ocultarPass,
                    decoration: const InputDecoration(
                      labelText: 'Confirmar Contraseña o PIN *',
                      prefixIcon: Icon(Icons.verified_user_outlined),
                    ),
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton(
                    onPressed:
                        (vm.cargando || verificandoLogin) ? null : guardarYSubir,
                    child: vm.cargando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.3,
                              color: Colors.white,
                            ),
                          )
                        : const Text('☁️ Crear Cuenta y Subir Finca a la Nube'),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
