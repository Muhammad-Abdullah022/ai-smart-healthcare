import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Doctors the user marked with a heart (saved on this phone).
class FavoriteDoctors extends ValueNotifier<Set<String>> {
  FavoriteDoctors._() : super(<String>{}) {
    _load();
  }
  static final FavoriteDoctors instance = FavoriteDoctors._();
  static const _key = 'favorite_doctors';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      value = {...prefs.getStringList(_key) ?? const <String>[]};
    } catch (_) {}
  }

  bool has(String id) => value.contains(id);

  Future<void> set(String id, bool on) async {
    value = on ? {...value, id} : ({...value}..remove(id));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, value.toList());
    } catch (_) {}
  }
}
