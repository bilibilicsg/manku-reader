import 'dart:convert';

import 'package:mhk_source/mhk_source.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 用户导入的数据源持久化：源规则 JSON、当前激活源、被停用的源。
class SourceStore {
  static const _kRules = 'sources.v2';
  static const _kActive = 'sources.active.v2';
  static const _kDisabled = 'sources.disabled.v2';

  /// 读取全部已导入的源规则。坏掉的条目跳过，不影响其它源。
  Future<List<SourceRule>> loadRules() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kRules);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      final rules = <SourceRule>[];
      for (final e in list) {
        try {
          rules.add(SourceRule.parse(e as Map<String, dynamic>));
        } catch (_) {
          // 单条损坏忽略
        }
      }
      return rules;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveRules(List<SourceRule> rules) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kRules,
      jsonEncode(rules.map((e) => e.toJson()).toList()),
    );
  }

  Future<String?> loadActiveId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kActive);
  }

  Future<void> saveActiveId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_kActive);
    } else {
      await prefs.setString(_kActive, id);
    }
  }

  Future<Set<String>> loadDisabledIds() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_kDisabled);
    return (list ?? const <String>[]).toSet();
  }

  Future<void> saveDisabledIds(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kDisabled, ids.toList());
  }
}
