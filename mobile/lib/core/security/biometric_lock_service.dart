import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class BiometricLockService {
  static const String _prefKey = 'omahkas_biometric_lock_enabled';
  static const String _loginEmailKey = 'omahkas_biometric_login_email';
  static const String _loginPasswordKey = 'omahkas_biometric_login_password';

  final LocalAuthentication _auth;
  final FlutterSecureStorage _storage;

  BiometricLockService({
    LocalAuthentication? auth,
    FlutterSecureStorage? storage,
  })  : _auth = auth ?? LocalAuthentication(),
        _storage = storage ?? const FlutterSecureStorage();

  bool get isPlatformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<bool> isBiometricAvailable() async {
    if (!isPlatformSupported) {
      return false;
    }
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      return canCheck || isSupported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isLockEnabled() async {
    if (!isPlatformSupported) {
      return false;
    }
    try {
      final raw = await _storage.read(key: _prefKey);
      return raw == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<void> setLockEnabled(bool enabled) async {
    if (!isPlatformSupported) {
      return;
    }
    await _storage.write(key: _prefKey, value: enabled ? 'true' : 'false');
  }

  Future<void> saveBiometricLoginCredentials({
    required String email,
    required String password,
  }) async {
    if (!isPlatformSupported) {
      return;
    }
    await _storage.write(key: _loginEmailKey, value: email);
    await _storage.write(key: _loginPasswordKey, value: password);
  }

  Future<({String email, String password})?> getBiometricLoginCredentials() async {
    if (!isPlatformSupported) {
      return null;
    }
    try {
      final email = await _storage.read(key: _loginEmailKey);
      final password = await _storage.read(key: _loginPasswordKey);
      if (email == null ||
          email.isEmpty ||
          password == null ||
          password.isEmpty) {
        return null;
      }
      return (email: email, password: password);
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasBiometricLoginCredentials() async {
    final creds = await getBiometricLoginCredentials();
    return creds != null;
  }

  Future<void> clearBiometricLoginCredentials() async {
    if (!isPlatformSupported) {
      return;
    }
    await _storage.delete(key: _loginEmailKey);
    await _storage.delete(key: _loginPasswordKey);
  }

  Future<bool> authenticate({
    String reason = 'Verifikasi identitas untuk membuka OmahKas',
  }) async {
    if (!isPlatformSupported) {
      return true;
    }
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}

final biometricLockServiceProvider = Provider<BiometricLockService>((ref) {
  return BiometricLockService();
});

class BiometricLockNotifier extends Notifier<bool> {
  @override
  bool build() {
    _restore();
    return false;
  }

  Future<void> _restore() async {
    final enabled = await ref.read(biometricLockServiceProvider).isLockEnabled();
    state = enabled;
  }

  Future<bool> toggle(bool enable) async {
    final service = ref.read(biometricLockServiceProvider);
    final available = await service.isBiometricAvailable();
    if (!available) {
      return false;
    }
    final ok = await service.authenticate(
      reason: enable
          ? 'Konfirmasi untuk mengaktifkan Kunci Biometrik OmahKas'
          : 'Konfirmasi untuk menonaktifkan Kunci Biometrik OmahKas',
    );
    if (!ok) {
      return false;
    }
    await service.setLockEnabled(enable);
    state = enable;
    return true;
  }
}

final biometricLockEnabledProvider =
    NotifierProvider<BiometricLockNotifier, bool>(BiometricLockNotifier.new);
