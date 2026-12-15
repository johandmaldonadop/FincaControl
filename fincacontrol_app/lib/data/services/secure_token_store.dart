import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Almacenamiento cifrado de tokens de sesión (Android Keystore / iOS Keychain).
/// MEJ-02: Reemplaza SharedPreferences para JWT y Refresh Tokens, eliminando
/// cualquier persistencia de contraseñas en texto plano.
class SecureTokenStore {
  static const String _kAccessToken = 'fc_secure_jwt_access_v1';
  static const String _kRefreshToken = 'fc_secure_jwt_refresh_v1';

  final bool usarMemoria;
  final FlutterSecureStorage? _storage;
  final Map<String, String> _mem = {};

  SecureTokenStore({this.usarMemoria = false})
      : _storage = usarMemoria
            ? null
            : const FlutterSecureStorage(
                aOptions: AndroidOptions(encryptedSharedPreferences: true),
              );

  Future<String?> leerAccessToken() => _leer(_kAccessToken);
  Future<String?> leerRefreshToken() => _leer(_kRefreshToken);

  Future<void> guardarTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    await _escribir(_kAccessToken, accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _escribir(_kRefreshToken, refreshToken);
    }
  }

  Future<void> limpiarTokens() async {
    await _eliminar(_kAccessToken);
    await _eliminar(_kRefreshToken);
  }

  Future<String?> _leer(String key) async {
    if (usarMemoria || _storage == null) return _mem[key];
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return _mem[key];
    }
  }

  Future<void> _escribir(String key, String value) async {
    _mem[key] = value;
    if (usarMemoria || _storage == null) return;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }

  Future<void> _eliminar(String key) async {
    _mem.remove(key);
    if (usarMemoria || _storage == null) return;
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }
}
