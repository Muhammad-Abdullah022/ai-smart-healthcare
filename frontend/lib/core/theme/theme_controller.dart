import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_colors.dart';

/// Light / dark / follow-the-phone. Saved on the phone; Settings → Appearance changes it.
class ThemeController extends ChangeNotifier {
  ThemeController._();
  static final ThemeController instance = ThemeController._();

  static const _key = 'theme_mode';
  ThemeMode mode = ThemeMode.light;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      mode = ThemeMode.values.firstWhere((m) => m.name == prefs.getString(_key), orElse: () => ThemeMode.light);
    } catch (_) {}
  }

  Future<void> set(ThemeMode m) async {
    mode = m;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, m.name);
    } catch (_) {}
  }

  /// Is the dark palette in use right now?
  bool isDark(Brightness platform) =>
      mode == ThemeMode.dark || (mode == ThemeMode.system && platform == Brightness.dark);

  /// Switch AppColors and repaint every screen that is already built.
  static void apply(bool dark, BuildContext? root) {
    if (AppColors.dark == dark) return;
    AppColors.dark = dark;
    if (root == null) return;
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    (root as Element).visitChildren(rebuild);
  }
}
