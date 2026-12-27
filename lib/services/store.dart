import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small JSON documents kept on the device.
///
/// Reading never fails: a missing or damaged document comes back empty. When
/// storage is unavailable (a locked-down browser) values last for the session.
class Store {
  Store._(this._prefs);

  /// Keeps everything in memory. For tests and previews.
  Store.memory() : _prefs = null;

  static Future<Store> open() async {
    try {
      return Store._(await SharedPreferences.getInstance());
    } on Object catch (e) {
      debugPrint('Storage is unavailable: $e');
      return Store.memory();
    }
  }

  final SharedPreferences? _prefs;
  final Map<String, String> _memory = {};

  Json read(String key) {
    try {
      final raw = _prefs?.getString(key) ?? _memory[key];
      if (raw == null) return const Json({});
      final value = jsonDecode(raw);
      return Json(value is Map ? value.cast<String, Object?>() : const {});
    } on Object catch (e) {
      debugPrint('Ignoring damaged "$key": $e');
      return const Json({});
    }
  }

  Future<void> write(String key, Map<String, Object?> value) async {
    final raw = jsonEncode(value);
    _memory[key] = raw;
    try {
      await _prefs?.setString(key, raw);
    } on Object catch (e) {
      debugPrint('Could not save "$key": $e');
    }
  }
}

/// Typed access to a document whose contents cannot be trusted.
extension type const Json(Map<String, Object?> map) {
  bool flag(String key, {required bool fallback}) {
    final v = map[key];
    return v is bool ? v : fallback;
  }

  int integer(String key, {int fallback = 0, int min = 0}) {
    final v = map[key];
    return v is num && v.isFinite && v >= min ? v.toInt() : fallback;
  }

  String text(String key, {String fallback = ''}) {
    final v = map[key];
    return v is String ? v : fallback;
  }

  T option<T extends Enum>(String key, List<T> values, T fallback) {
    final v = map[key];
    return values.where((e) => e.name == v).firstOrNull ?? fallback;
  }

  Json child(String key) {
    final v = map[key];
    return Json(v is Map ? v.cast<String, Object?>() : const {});
  }

  /// Only the elements that really are of type [T].
  List<T> items<T>(String key) {
    final v = map[key];
    return v is List ? v.whereType<T>().toList() : <T>[];
  }
}
