import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mhk_source/mhk_source.dart';

import '../config/build_config.dart';
import '../data/source_provider.dart';
import '../storage/source_store.dart';

/// 一次导入的结果。
class ImportResult {
  const ImportResult({
    required this.ok,
    required this.message,
    this.rule,
  });

  final bool ok;
  final String message;
  final SourceRule? rule;
}

/// 数据源总控：持有注册表、当前激活源，负责导入/删除/启停与持久化。
///
/// 内置源（正式版）只是预置项：可以停用、可以被用户导入的同 id 源覆盖，
/// 但不会被删除。[kPureReader] 为 true 时一个源都不预置。
class SourceState extends ChangeNotifier implements SourceProvider {
  SourceState({
    SourceStore? store,
    bool? includeBuiltIn,
    Map<String, ComicSource>? builtIns,
  })  : _store = store ?? SourceStore(),
        _includeBuiltIn = includeBuiltIn ?? !kPureReader,
        _builtIns = builtIns ??
            (kPureReader ? const {} : {'manhuaku': ManhuakuSource()});

  final SourceStore _store;
  final bool _includeBuiltIn;
  final Map<String, ComicSource> _builtIns;

  bool _ready = false;
  bool get ready => _ready;

  String? _activeId;
  final Set<String> _disabled = <String>{};
  final Map<String, SourceRule> _rules = <String, SourceRule>{};

  @override
  ComicSource? get activeSource {
    final id = _activeId;
    if (id == null) return null;
    if (_disabled.contains(id)) return null;
    final rule = _rules[id];
    if (rule != null) return JsonRuleSource(rule);
    final builtIn = _builtIns[id];
    if (builtIn != null) return builtIn;
    return null;
  }

  /// 当前源 id；无源为 null。
  String? get activeId =>
      activeSource == null ? null : _activeId;

  @override
  bool get supportsLines {
    final s = activeSource;
    return s is ManhuakuSource;
  }

  @override
  Map<String, String> get imageHeaders {
    final s = activeSource;
    if (s is ManhuakuSource) {
      return {'Referer': 'https://www.manhuaku.com.cn/'};
    }
    if (s is JsonRuleSource) return s.rule.headers;
    return const {};
  }

  /// 全部可用的源（内置 + 已导入），停用的也在列表里，UI 自己标记。
  List<ComicSource> get sources {
    final out = <ComicSource>[];
    final ids = <String>{};
    if (_includeBuiltIn) {
      for (final e in _builtIns.entries) {
        if (_rules.containsKey(e.key)) continue; // 用户导入的同 id 覆盖内置
        out.add(e.value);
        ids.add(e.key);
      }
    }
    for (final rule in _rules.values) {
      out.add(JsonRuleSource(rule));
      ids.add(rule.id);
    }
    return List.unmodifiable(out);
  }

  bool isBuiltIn(String id) => _includeBuiltIn && _builtIns.containsKey(id);

  bool isEnabled(String id) => !_disabled.contains(id);

  bool hasSourceId(String id) => isBuiltIn(id) || _rules.containsKey(id);

  Future<void> init() async {
    // 完整版不承认用户导入的源（没有入口，历史残留也不生效），只留内置源。
    if (kPureReader) {
      final rules = await _store.loadRules();
      for (final r in rules) {
        _rules[r.id] = r;
      }
    }
    _disabled.addAll(await _store.loadDisabledIds());
    _activeId = await _store.loadActiveId();

    // 漫库完整版只有内置源，且不提供任何管理入口：强制启用以避免历史遗留的
    // 停用记录让 App 卡在「无数据源」状态。
    if (!kPureReader) {
      _disabled.clear();
      _activeId = _builtIns.keys.isEmpty ? null : _builtIns.keys.first;
      await _persist();
    }

    // 没有激活源或激活源已不可用时，自动挑第一个可用源。
    if (_activeId == null || !_isUsable(_activeId!)) {
      final first = sources.where((s) => !_disabled.contains(s.id)).toList();
      _activeId = first.isEmpty ? null : first.first.id;
      await _store.saveActiveId(_activeId);
    }
    _ready = true;
    notifyListeners();
  }

  bool _isUsable(String id) => hasSourceId(id) && !_disabled.contains(id);

  /// 导入源：支持整段 JSON 文本或单个规则对象；同 id 视为更新。
  Future<ImportResult> importFromJson(String text) async {
    if (text.trim().isEmpty) {
      return const ImportResult(ok: false, message: '内容为空');
    }
    final SourceRule rule;
    try {
      rule = SourceRule.parse(_decode(text));
    } on SourceRuleException catch (e) {
      return ImportResult(ok: false, message: e.message);
    } catch (e) {
      return ImportResult(ok: false, message: 'JSON 解析失败：$e');
    }
    final existed = _rules.containsKey(rule.id);
    _rules[rule.id] = rule;
    _disabled.remove(rule.id);
    if (_activeId == null || !_isUsable(_activeId!)) {
      _activeId = rule.id;
    }
    await _persist();
    notifyListeners();
    return ImportResult(
      ok: true,
      message: existed ? '已更新数据源「${rule.name}」' : '已导入数据源「${rule.name}」',
      rule: rule,
    );
  }

  Map<String, dynamic> _decode(String text) {
    final decoded = _jsonDecode(text);
    if (decoded is Map<String, dynamic>) {
      // 允许 {"sources":[...]} 形式
      final list = decoded['sources'];
      if (list is List && list.length == 1 && !decoded.containsKey('schema')) {
        return list.first as Map<String, dynamic>;
      }
      return decoded;
    }
    if (decoded is List && decoded.length == 1) {
      return decoded.first as Map<String, dynamic>;
    }
    throw const SourceRuleException('需要单个源对象（不是数组）');
  }

  Object? _jsonDecode(String text) {
    try {
      return const JsonDecoder().convert(text);
    } catch (e) {
      throw SourceRuleException('JSON 解析失败：$e');
    }
  }

  /// 删除源；内置源只能停用，不能删。
  Future<void> remove(String id) async {
    if (isBuiltIn(id)) {
      await setEnabled(id, false);
      return;
    }
    _rules.remove(id);
    _disabled.remove(id);
    if (_activeId == id) {
      final next = sources.where((s) => !_disabled.contains(s.id)).toList();
      _activeId = next.isEmpty ? null : next.first.id;
    }
    await _persist();
    notifyListeners();
  }

  Future<void> setActive(String id) async {
    if (!_isUsable(id)) return;
    _activeId = id;
    await _persist();
    notifyListeners();
  }

  Future<void> setEnabled(String id, bool enabled) async {
    // 完整版的内置源不可停用。
    if (!kPureReader && isBuiltIn(id)) return;
    if (enabled) {
      _disabled.remove(id);
    } else {
      _disabled.add(id);
      if (_activeId == id) {
        final next = sources.where((s) => !_disabled.contains(s.id)).toList();
        _activeId = next.isEmpty ? null : next.first.id;
      }
    }
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    await _store.saveRules(_rules.values.toList());
    await _store.saveActiveId(_activeId);
    await _store.saveDisabledIds(_disabled);
  }
}
