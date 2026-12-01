import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Safe cross-platform wrapper around `local_auth` for fingerprint / face unlock.
/// Gracefully reports unsupported on Web or emulators without biometric hardware.
class LotusBiometricService {
  LotusBiometricService({
    required this.prefs,
    LocalAuthentication? localAuth,
  }) : _localAuth = localAuth ?? LocalAuthentication();

  final SharedPreferences prefs;
  final LocalAuthentication _localAuth;

  static const String _enabledKey = 'lotus_biometric_lock_enabled';

  bool get isEnabled => prefs.getBool(_enabledKey) ?? false;

  Future<void> setEnabled(bool value) async {
    await prefs.setBool(_enabledKey, value);
  }

  Future<bool> isSupported() async {
    if (kIsWeb) return false;
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported || canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({
    String reason = 'Confirme sua identidade para acessar o Lotus',
  }) async {
    if (kIsWeb) return true;
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
