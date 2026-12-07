import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/repository.dart';
import '../domain/library_models.dart';
import '../storage/library_store.dart';

/// 导入结果：新增多少收藏/历史，跳过多少重复。
class ImportSummary {
  final int shelfAdded;
  final int historyAdded;
  final int skipped;

  const ImportSummary({
    required this.shelfAdded,
    required this.historyAdded,
    required this.skipped,
  });

  String get message =>
      '新增 ${shelfAdded} 条收藏、${historyAdded} 条历史' +
      (skipped > 0 ? '，跳过 ${skipped} 条重复' : '');
}

/// 全局状态：书架 / 历史 / 设置。UI 通过 Provider 读取。
class AppState extends ChangeNotifier {
  AppState({required this.repository, required this.store});

  final ComicRepository repository;
  final LibraryStore store;

  /// 阅读历史上限：只保留最近 50 部，超过 90 天未读的自动清理。
  static const int maxHistory = 50;
  static const Duration historyTtl = Duration(days: 90);

  bool ready = false;
  List<ShelfItem> shelf = [];
  List<ReadingHistory> history = [];
  AppSettings settings = const AppSettings();

  Future<void> init() async {
    shelf = await store.loadShelf();
    history = await store.loadHistory();
    history = _pruneHistory(history);
    settings = await store.loadSettings();
    ready = true;
    notifyListeners();
  }

  bool isOnShelf(String comicId) => shelf.any((e) => e.comicId == comicId);

  void toggleShelf({
    required String comicId,
    required String title,
    String cover = '',
    String latestChapter = '',
  }) {
    if (isOnShelf(comicId)) {
      shelf = shelf.where((e) => e.comicId != comicId).toList();
    } else {
      shelf = [
        ShelfItem(
          comicId: comicId,
          title: title,
          cover: cover,
          latestChapter: latestChapter,
          updatedAt: DateTime.now(),
        ),
        ...shelf,
      ];
    }
    notifyListeners();
    store.saveShelf(shelf);
  }

  List<ReadingHistory> get recentHistory {
    final sorted = [...history]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return sorted;
  }

  ReadingHistory? historyFor(String comicId) {
    for (final h in history) {
      if (h.comicId == comicId) return h;
    }
    return null;
  }

  void recordHistory({
    required String comicId,
    required String title,
    required String cover,
    required String chapterId,
    required String chapterName,
    int page = 1,
    int total = 0,
  }) {
    history = [
      ReadingHistory(
        comicId: comicId,
        title: title,
        cover: cover,
        chapterId: chapterId,
        chapterName: chapterName,
        page: page,
        total: total,
        updatedAt: DateTime.now(),
      ),
      ...history.where((e) => e.comicId != comicId),
    ];
    history = _pruneHistory(history, keepFirst: comicId);
    notifyListeners();
    store.saveHistory(history);
  }

  /// 按「90 天内读过 + 最多 50 条」清理；keepFirst 保证刚读过的那本不被淘汰。
  List<ReadingHistory> _pruneHistory(List<ReadingHistory> items,
      {String? keepFirst}) {
    final cutoff = DateTime.now().subtract(historyTtl);
    final kept = <ReadingHistory>[];
    for (final item in items) {
      if (item.updatedAt.isBefore(cutoff) && item.comicId != keepFirst) {
        continue;
      }
      kept.add(item);
    }
    kept.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (kept.length > maxHistory) kept.removeRange(maxHistory, kept.length);
    return kept;
  }

  void removeHistory(String comicId) {
    history = history.where((e) => e.comicId != comicId).toList();
    notifyListeners();
    store.saveHistory(history);
  }

  void clearHistory() {
    history = [];
    notifyListeners();
    store.saveHistory(history);
  }

  /// 导出书架 + 阅读历史上传/备份用的 JSON。
  String exportLibraryJson() => const JsonEncoder.withIndent(' ').convert({
        'app': 'manku',
        'version': 1,
        'exportedAt': DateTime.now().toIso8601String(),
        'shelf': shelf.map((e) => e.toJson()).toList(),
        'history': history.map((e) => e.toJson()).toList(),
      });

  /// 合并导入：收藏取并集，历史按 comicId 取 updatedAt 更新的一条。
  ImportSummary importLibraryJson(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const FormatException('不是合法的 JSON');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('文件格式不正确');
    }
    final rawShelf = decoded['shelf'];
    final rawHistory = decoded['history'];
    if (rawShelf is! List && rawHistory is! List) {
      throw const FormatException('文件里没有书架或历史数据');
    }

    var shelfAdded = 0;
    var historyAdded = 0;
    var skipped = 0;

    if (rawShelf is List) {
      final existing = {for (final e in shelf) e.comicId};
      final incoming = <ShelfItem>[];
      for (final raw in rawShelf) {
        if (raw is! Map<String, dynamic>) {
          skipped++;
          continue;
        }
        final item = ShelfItem.fromJson(raw);
        if (item.comicId.isEmpty) {
          skipped++;
          continue;
        }
        if (existing.contains(item.comicId)) {
          skipped++;
          continue;
        }
        existing.add(item.comicId);
        incoming.add(item);
        shelfAdded++;
      }
      shelf = [...incoming, ...shelf];
    }

    if (rawHistory is List) {
      final byId = {for (final e in history) e.comicId: e};
      for (final raw in rawHistory) {
        if (raw is! Map<String, dynamic>) {
          skipped++;
          continue;
        }
        final item = ReadingHistory.fromJson(raw);
        if (item.comicId.isEmpty) {
          skipped++;
          continue;
        }
        final old = byId[item.comicId];
        if (old == null || item.updatedAt.isAfter(old.updatedAt)) {
          if (old == null) historyAdded++;
          byId[item.comicId] = item;
        } else {
          skipped++;
        }
      }
      history = byId.values.toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }

    notifyListeners();
    store.saveShelf(shelf);
    store.saveHistory(history);
    return ImportSummary(
      shelfAdded: shelfAdded,
      historyAdded: historyAdded,
      skipped: skipped,
    );
  }

  void updateSettings(AppSettings s) {
    settings = s;
    notifyListeners();
    store.saveSettings(s);
  }
}
