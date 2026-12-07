/// 书架 / 历史 / 设置 的持久化模型。
library;

class ShelfItem {
  final String comicId;
  final String title;
  final String cover;
  final String latestChapter;
  final DateTime updatedAt;

  const ShelfItem({
    required this.comicId,
    required this.title,
    this.cover = '',
    this.latestChapter = '',
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'comicId': comicId,
        'title': title,
        'cover': cover,
        'latestChapter': latestChapter,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory ShelfItem.fromJson(Map<String, dynamic> j) => ShelfItem(
        comicId: j['comicId'] as String,
        title: j['title'] as String? ?? '',
        cover: j['cover'] as String? ?? '',
        latestChapter: j['latestChapter'] as String? ?? '',
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

class ReadingHistory {
  final String comicId;
  final String title;
  final String cover;
  final String chapterId;
  final String chapterName;
  final int page;
  final int total;
  final DateTime updatedAt;

  const ReadingHistory({
    required this.comicId,
    required this.title,
    this.cover = '',
    required this.chapterId,
    this.chapterName = '',
    this.page = 1,
    this.total = 0,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'comicId': comicId,
        'title': title,
        'cover': cover,
        'chapterId': chapterId,
        'chapterName': chapterName,
        'page': page,
        'total': total,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory ReadingHistory.fromJson(Map<String, dynamic> j) => ReadingHistory(
        comicId: j['comicId'] as String,
        title: j['title'] as String? ?? '',
        cover: j['cover'] as String? ?? '',
        chapterId: j['chapterId'] as String? ?? '',
        chapterName: j['chapterName'] as String? ?? '',
        page: (j['page'] as num?)?.toInt() ?? 1,
        total: (j['total'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

class AppSettings {
  /// 0 = 自动（默认线路）；否则为 SourceLine.id。
  final int lineId;

  /// 0 = 横向翻页；1 = 条漫（纵向连续滚动）。
  final int readingMode;

  const AppSettings({this.lineId = 0, this.readingMode = 0});

  Map<String, dynamic> toJson() => {'lineId': lineId, 'readingMode': readingMode};

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        lineId: (j['lineId'] as num?)?.toInt() ?? 0,
        readingMode: (j['readingMode'] as num?)?.toInt() ?? 0,
      );
}
