import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fingerprint / face lock. When on, the app asks for the phone's fingerprint, face or PIN when it opens
/// and when it comes back after more than a minute in the background. Nothing biometric ever leaves the
/// phone: Android/iOS checks it and only tells the app "yes" or "no".
class AppLock extends ChangeNotifier {
  AppLock._();
  static final AppLock instance = AppLock._();

  static const _key = 'app_lock_enabled';
  static const lockAfter = Duration(minutes: 1);

  final _auth = LocalAuthentication();
  bool enabled = false;
  bool locked = false;
  DateTime? _pausedAt;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled = (prefs.getBool(_key) ?? false) && await available();
    } catch (_) {
      enabled = false;
    }
    locked = enabled;
    notifyListeners();
  }

  /// Phones only (not the web), and only if the phone has a fingerprint, face or screen lock set up.
  Future<bool> available() async {
    if (kIsWeb) return false;
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({String reason = 'Unlock AI Smart Healthcare'}) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(stickyAuth: true, biometricOnly: false),
      );
    } catch (_) {
      return false;
    }
  }

  /// Turn on only after a successful check, so nobody locks themselves out by mistake.
  Future<bool> setEnabled(bool on) async {
    if (on && !await authenticate(reason: 'Confirm to turn on fingerprint / face lock')) return false;
    enabled = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, on);
    notifyListeners();
    return true;
  }

  Future<void> unlock() async {
    if (await authenticate()) {
      locked = false;
      notifyListeners();
    }
  }

  void paused() => _pausedAt = DateTime.now();

  void resumed() {
    if (enabled && _pausedAt != null && DateTime.now().difference(_pausedAt!) > lockAfter) {
      locked = true;
      notifyListeners();
    }
    _pausedAt = null;
  }
}
