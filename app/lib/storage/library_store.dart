import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/library_models.dart';

/// 本地持久化：书架、历史、设置。用 SharedPreferences 存 JSON，MVP 足够。
class LibraryStore {
  static const _kShelf = 'shelf.v1';
  static const _kHistory = 'history.v1';
  static const _kSettings = 'settings.v1';
  static const _kSession = 'auth.v1';

  Future<List<ShelfItem>> loadShelf() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kShelf);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => ShelfItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveShelf(List<ShelfItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _kShelf, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  Future<List<ReadingHistory>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kHistory);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => ReadingHistory.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<ReadingHistory> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _kHistory, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kSettings);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<Map<String, String>?> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kSession);
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return m.map((k, v) => MapEntry(k, v as String));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSession(Map<String, String> session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSession, jsonEncode(session));
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kSession);
  }

  Future<void> saveSettings(AppSettings s) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSettings, jsonEncode(s.toJson()));
  }
}
