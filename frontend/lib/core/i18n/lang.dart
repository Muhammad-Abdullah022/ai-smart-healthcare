import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'strings_ur.dart';

/// App language for screens and buttons: English or Urdu (اردو, right-to-left).
/// The AI chat language is chosen separately inside each chat.
class Lang extends ChangeNotifier {
  Lang._();
  static final Lang instance = Lang._();

  static const _key = 'app_language';
  String code = 'en';

  bool get urdu => code == 'ur';
  Locale get locale => Locale(code);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      code = prefs.getString(_key) == 'ur' ? 'ur' : 'en';
    } catch (_) {}
  }

  Future<void> set(String c) async {
    code = c == 'ur' ? 'ur' : 'en';
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, code);
    } catch (_) {}
  }
}

/// Translate an English text of the app into the chosen language (falls back to English).
String tr(String english) => Lang.instance.urdu ? (urduStrings[english] ?? english) : english;
