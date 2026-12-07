/// 数据模型：与 manhuaku.com.cn 源协议一一对应。
library;

/// 搜索结果条目。
class ComicSummary {
  final String id;
  final String title;
  final String cover;
  final String latest;

  const ComicSummary({
    required this.id,
    required this.title,
    this.cover = '',
    this.latest = '',
  });

  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'cover': cover, 'latest': latest};

  factory ComicSummary.fromJson(Map<String, dynamic> j) => ComicSummary(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        cover: j['cover'] as String? ?? '',
        latest: j['latest'] as String? ?? '',
      );
}

/// 章节。index 从 1 开始，按目录正序。
class Chapter {
  final String id;
  final String name;
  final int index;

  const Chapter({required this.id, required this.name, required this.index});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'index': index};

  factory Chapter.fromJson(Map<String, dynamic> j) => Chapter(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        index: (j['index'] as num?)?.toInt() ?? 0,
      );
}

/// 作品详情。
class ComicDetail {
  final String id;
  final String title;
  final String status;
  final String author;
  final String type;
  final String updated;
  final String description;
  final String cover;
  final List<Chapter> chapters;

  const ComicDetail({
    required this.id,
    required this.title,
    this.status = '',
    this.author = '',
    this.type = '',
    this.updated = '',
    this.description = '',
    this.cover = '',
    this.chapters = const [],
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'status': status,
        'author': author,
        'type': type,
        'updated': updated,
        'description': description,
        'cover': cover,
        'chapters': chapters.map((c) => c.toJson()).toList(),
      };

  factory ComicDetail.fromJson(Map<String, dynamic> j) => ComicDetail(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        status: j['status'] as String? ?? '',
        author: j['author'] as String? ?? '',
        type: j['type'] as String? ?? '',
        updated: j['updated'] as String? ?? '',
        description: j['description'] as String? ?? '',
        cover: j['cover'] as String? ?? '',
        chapters: ((j['chapters'] as List?) ?? const [])
            .map((e) => Chapter.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// 一章的图片列表（1..total）。
class ChapterPages {
  final int total;
  final String baseUrl;
  final List<String> images;

  const ChapterPages({
    required this.total,
    required this.baseUrl,
    required this.images,
  });
}

/// 图床线路。
class SourceLine {
  final int id;
  final String name;
  final String url;
  final bool isDefault;

  const SourceLine({
    required this.id,
    required this.name,
    required this.url,
    this.isDefault = false,
  });
}

/// 分类/标签筛选项。
class CategoryTag {
  final int id;
  final String name;

  const CategoryTag({required this.id, required this.name});
}

/// 分类筛选条件。id 均为站点数字编号（category 1=日本 2=韩国 3=大陆；
/// status 1=连载 2=完结；tag 见 /categories 页）。
class ComicFilter {
  final int? category;
  final int? tag;
  final int? status;
  final int page;

  const ComicFilter({this.category, this.tag, this.status, this.page = 1});

  Map<String, String> toQuery() => {
        if (category != null) 'category': '$category',
        if (tag != null) 'tag': '$tag',
        if (status != null) 'status': '$status',
        if (page > 1) 'page': '$page',
      };
}

/// 资讯列表条目。
class NewsItem {
  final String slug;
  final String title;
  final String date;
  final String cover;
  final String summary;

  const NewsItem({
    required this.slug,
    required this.title,
    this.date = '',
    this.cover = '',
    this.summary = '',
  });
}

/// 资讯正文：段落 + 插图（按出现顺序分开存，够用且好渲染）。
class NewsDetail {
  final String slug;
  final String title;
  final String date;
  final String cover;
  final List<String> paragraphs;
  final List<String> images;

  const NewsDetail({
    required this.slug,
    required this.title,
    this.date = '',
    this.cover = '',
    this.paragraphs = const [],
    this.images = const [],
  });
}

/// 站点首页分区（推荐/热门/最新等）。
class HomeSection {
  final String title;
  final String subtitle;
  final List<ComicSummary> items;

  const HomeSection({
    required this.title,
    this.subtitle = '',
    this.items = const [],
  });
}

/// 登录验证码：text 是算术表达式（如 "14 - 13"），App 直接算答案。
class Captcha {
  final String id;
  final String text;

  const Captcha({required this.id, required this.text});

  /// 解析并计算表达式答案；解析失败返回 null。
  int? solve() {
    final m = RegExp(r'^\s*(\d+)\s*([+\-×xX*÷/])\s*(\d+)\s*$').firstMatch(text);
    if (m == null) return null;
    final a = int.parse(m.group(1)!);
    final b = int.parse(m.group(3)!);
    final op = m.group(2)!;
    switch (op) {
      case '+':
        return a + b;
      case '-':
        return a - b;
      case '×':
      case 'x':
      case 'X':
      case '*':
        return a * b;
      case '÷':
      case '/':
        return b == 0 ? null : a ~/ b;
    }
    return null;
  }
}

/// 登录结果：cookies 是 "a=1; b=2" 的原始串，会话期间作为 Cookie 请求头带上。
class LoginResult {
  final bool success;
  final String message;
  final String cookies;

  const LoginResult({
    required this.success,
    this.message = '',
    this.cookies = '',
  });
}
