/// 本地漫画（用户导入的 zip/cbz/图片）的持久化模型。
///
/// 所有路径一律存「相对于本地漫画库根目录」的相对路径，
/// 由 [LocalStore] 负责拼接成绝对路径，避免 app 目录变化导致失效。
library;

class LocalChapter {
  final String name;

  /// 页图片的相对路径列表（已按自然顺序排序）。
  final List<String> pages;

  const LocalChapter({required this.name, required this.pages});

  Map<String, dynamic> toJson() => {'name': name, 'pages': pages};

  factory LocalChapter.fromJson(Map<String, dynamic> j) => LocalChapter(
        name: j['name'] as String? ?? '',
        pages: (j['pages'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

class LocalComic {
  final String id;
  final String title;

  /// 封面相对路径，可为空（无封面时 UI 显示占位）。
  final String coverPath;

  final List<LocalChapter> chapters;
  final DateTime addedAt;

  /// 上次阅读的全局页索引（0-based，跨章节连续编号），默认 0。
  final int lastPage;

  const LocalComic({
    required this.id,
    required this.title,
    this.coverPath = '',
    required this.chapters,
    required this.addedAt,
    this.lastPage = 0,
  });

  int get totalPages => chapters.fold(0, (sum, c) => sum + c.pages.length);

  LocalComic copyWith({int? lastPage}) => LocalComic(
        id: id,
        title: title,
        coverPath: coverPath,
        chapters: chapters,
        addedAt: addedAt,
        lastPage: lastPage ?? this.lastPage,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'coverPath': coverPath,
        'chapters': chapters.map((c) => c.toJson()).toList(),
        'addedAt': addedAt.toIso8601String(),
        'lastPage': lastPage,
      };

  factory LocalComic.fromJson(Map<String, dynamic> j) => LocalComic(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? '',
        coverPath: j['coverPath'] as String? ?? '',
        chapters: (j['chapters'] as List<dynamic>? ?? const [])
            .map((e) => LocalChapter.fromJson(e as Map<String, dynamic>))
            .toList(),
        addedAt: DateTime.tryParse(j['addedAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        lastPage: (j['lastPage'] as num?)?.toInt() ?? 0,
      );
}

class LocalLibrary {
  final List<LocalComic> comics;

  const LocalLibrary({this.comics = const []});

  Map<String, dynamic> toJson() => {
        'comics': comics.map((c) => c.toJson()).toList(),
      };

  factory LocalLibrary.fromJson(Map<String, dynamic> j) => LocalLibrary(
        comics: (j['comics'] as List<dynamic>? ?? const [])
            .map((e) => LocalComic.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
