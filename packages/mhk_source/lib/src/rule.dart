/// 声明式数据源规则（用户导入的源 JSON 的可执行形式）。
///
/// 规则里的字段大多是「选择器表达式」，语法见 `docs/source-format.md`：
///
/// - `<CSS selector>`：取选中元素的文本；
/// - `<CSS selector>@attr`：取属性，`@text` 等价于取文本；
/// - `<CSS selector>#regex`：对取值再跑正则，取第 1 个捕获组；
/// - `{{href}}#regex`：对当前元素的 href 跑正则；
/// - `@background-image#url\('([^']+)'\)`：取 style 里的 url()。
///
/// URL 字段是模板字符串，支持 `{{key}}`、`{{page}}`、`{{id}}`、`{{chapterId}}`、
/// `{{base}}`、`{{index}}`、`{{latestChapter}}` 与 `{{href}}`。
library;

import 'dart:convert';

/// 模板里允许出现的变量名。
const Set<String> kRuleVariables = {
  'key',
  'page',
  'id',
  'chapterId',
  'base',
  'index',
  'latestChapter',
  'href',
};

/// 一组取值规则（选择器表达式的解析结果）。
class RuleSelectors {
  /// 元素选择器；null 表示当前元素或整页。
  final String? item;

  /// 取文本时使用的子选择器（可选，null 表示 item 自身的文本）。
  final String? text;

  /// 取的属性名；null 表示取文本。
  final String? attr;

  /// 对结果再跑的正则，取第 1 个捕获组。
  final String? regex;

  const RuleSelectors({this.item, this.text, this.attr, this.regex});

  /// 解析 `item@attr#regex` 形式的表达式。
  ///
  /// `#` 与 `@` 只在「后缀」位置切分，避免把 CSS id 选择器（`#comicPages`）
  /// 误当成正则后缀。
  static RuleSelectors parse(String expression) {
    final value = expression.trim();
    if (value.isEmpty) return const RuleSelectors();

    // 以 `@` 开头的表达式表示「直接在当前元素上取属性」，例如 `@data-src`
    // 例：`@background-image#url\\(([^)]+)\\)`（`#regex` 后缀照常生效）。
    if (value.startsWith('@')) {
      var rest = value.substring(1);
      String? pattern;
      final hashIndex = _regexSuffixIndex(rest);
      if (hashIndex >= 0) {
        pattern = rest.substring(hashIndex + 1);
        rest = rest.substring(0, hashIndex);
      }
      return RuleSelectors(
        attr: rest.trim(),
        regex: pattern == null || pattern.trim().isEmpty ? null : pattern,
      );
    }

    var rest = value;
    String? regex;
    final hash = _suffixIndex(rest, '#');
    if (hash >= 0) {
      regex = rest.substring(hash + 1);
      rest = rest.substring(0, hash);
    }

    String? attr;
    final at = _suffixIndex(rest, '@');
    if (at >= 0) {
      attr = rest.substring(at + 1).trim();
      rest = rest.substring(0, at);
    }

    final item = rest.trim();
    return RuleSelectors(
      item: item.isEmpty ? null : item,
      attr: attr == null || attr.isEmpty ? null : attr,
      regex: regex == null || regex.trim().isEmpty ? null : regex,
    );
  }

  bool get isEmpty => item == null && attr == null && regex == null && text == null;

  /// 找到 `#regex` 后缀的位置（`@attr` 单独成文时用）。
  static int _regexSuffixIndex(String value) {
    final hash = value.indexOf('#');
    if (hash <= 0) return -1;
    return hash;
  }

  /// 找到后缀符号的位置：不在开头、前一个字符不是空白/组合符。
  static int _suffixIndex(String value, String marker) {
    for (var i = 1; i < value.length; i++) {
      if (value[i] != marker) continue;
      final previous = value[i - 1];
      if (previous.trim().isEmpty) continue;
      if (previous == '>' || previous == '+' || previous == '~' || previous == ',') {
        continue;
      }
      return i;
    }
    return -1;
  }
}

/// 搜索结果规则。
class SearchRule {
  /// 搜索页 URL 模板，例如 `/search?query={{key}}&page={{page}}`。
  final String url;

  /// 结果条目选择器，例如 `a.book`。
  final String item;

  /// 作品 id 取值规则（通常是 `{{href}}#...`）。
  final String? id;

  /// 标题取值规则。
  final String? title;

  /// 封面取值规则。
  final String? cover;

  /// 最新章节取值规则。
  final String? latest;

  const SearchRule({
    required this.url,
    required this.item,
    this.id,
    this.title,
    this.cover,
    this.latest,
  });

  Map<String, dynamic> toJson() => {
        'url': url,
        'item': item,
        if (id != null) 'id': id,
        if (title != null) 'title': title,
        if (cover != null) 'cover': cover,
        if (latest != null) 'latest': latest,
      };
}

/// 章节目录规则。
class ChaptersRule {
  /// 章节列表页 URL 模板（相对详情页解析）；为空时直接解析详情页。
  final String? url;

  /// 章节链接选择器；为空时用详情页的 `a[href*=chapter]`。
  final String item;

  /// 章节 id 取值规则。
  final String id;

  /// 章节名取值规则。
  final String name;

  const ChaptersRule({
    this.url,
    this.item = '',
    this.id = '',
    this.name = '',
  });

  Map<String, dynamic> toJson() => {
        if (url != null) 'url': url,
        'item': item,
        'id': id,
        'name': name,
      };
}

/// 作品详情规则。
class DetailRule {
  /// 详情页 URL 模板，例如 `/comic/{{id}}.html`。
  final String url;

  final String? title;
  final String? cover;
  final String? status;
  final String? author;
  final String? description;

  /// 最新章节链接取值规则，供 [ChaptersRule.url] 的 `{{latestChapter}}` 使用。
  final String? latestChapter;

  /// 章节列表规则。
  final ChaptersRule chapters;

  const DetailRule({
    required this.url,
    this.title,
    this.cover,
    this.status,
    this.author,
    this.description,
    this.latestChapter,
    this.chapters = const ChaptersRule(),
  });

  Map<String, dynamic> toJson() => {
        'url': url,
        if (title != null) 'title': title,
        if (cover != null) 'cover': cover,
        if (status != null) 'status': status,
        if (author != null) 'author': author,
        if (description != null) 'description': description,
        if (latestChapter != null) 'latestChapter': latestChapter,
        'chapters': chapters.toJson(),
      };
}

/// 章节图片规则，两种写法二选一。
class PagesRule {
  /// 章节页 URL 模板，例如 `/chapter/{{id}}-{{chapterId}}.html`。
  final String url;

  /// 方案 A：总页数正则（第 1 个捕获组是数字）。
  final String? totalRegex;

  /// 方案 A：图片 base URL 正则。
  ///
  /// 页面里 base 是 JS 字符串拼接时，可以用多个捕获组，实现会按顺序拼接
  /// （例如 `'前缀/' + ('uuid' || '标题') + '/'` 可以写成 3 个捕获组）。
  final String? baseRegex;

  /// 方案 A：单张图片 URL 模板，例如 `{{base}}{{index}}.webp`。
  final String? imageUrl;

  /// 方案 B：图片元素选择器。
  final String? item;

  /// 方案 B：从元素上取图片地址的表达式，例如 `@src`。
  final String? urlField;

  const PagesRule({
    required this.url,
    this.totalRegex,
    this.baseRegex,
    this.imageUrl,
    this.item,
    this.urlField,
  });

  /// 是否为选择器方案。
  bool get usesSelector =>
      item != null && item!.trim().isNotEmpty && urlField != null && urlField!.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'url': url,
        if (totalRegex != null) 'totalRegex': totalRegex,
        if (baseRegex != null) 'baseRegex': baseRegex,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (item != null) 'item': item,
        if (urlField != null) 'urlField': urlField,
      };
}

/// 用户导入的源规则。
class SourceRule {
  /// 格式版本，目前固定为 1。
  final int schema;

  /// 唯一 id（小写字母/数字/下划线）。
  final String id;

  /// 展示名。
  final String name;

  /// 站点首页，用于补全相对 URL 与 Referer。
  final String homeUrl;

  /// 额外请求头（如 User-Agent）。
  final Map<String, String> headers;

  final SearchRule search;
  final DetailRule detail;
  final PagesRule pages;

  const SourceRule({
    this.schema = 1,
    required this.id,
    required this.name,
    this.homeUrl = '',
    this.headers = const {},
    required this.search,
    required this.detail,
    required this.pages,
  });

  /// 当前支持的 schema 版本。
  static const int currentSchema = 1;

  /// 解析并校验源 JSON。
  ///
  /// 任何字段不合法都会抛 [SourceRuleException]（message 可直接展示给用户）。
  static SourceRule parse(Map<String, dynamic> json) {
    final schemaValue = json['schema'];
    if (schemaValue is! int) {
      throw const SourceRuleException('缺少 schema 字段（应为 1）');
    }
    if (schemaValue != currentSchema) {
      throw SourceRuleException('不支持的源格式版本：$schemaValue（当前只支持 1）');
    }

    final id = _requiredString(json, 'id').trim();
    if (!_idPattern.hasMatch(id)) {
      throw const SourceRuleException('源 id 只能包含小写字母、数字和下划线（最长 64 位）');
    }

    final name = _requiredString(json, 'name').trim();
    if (name.isEmpty) {
      throw const SourceRuleException('源名称不能为空');
    }

    final homeUrl = _optionalString(json, 'homeUrl')?.trim() ?? '';
    final headers = _parseHeaders(json['headers']);

    final search = _parseSearch(_requiredMap(json, 'search'));
    final detail = _parseDetail(_requiredMap(json, 'detail'));
    final pages = _parsePages(_requiredMap(json, 'pages'));

    final rule = SourceRule(
      id: id,
      name: name,
      homeUrl: homeUrl,
      headers: headers,
      search: search,
      detail: detail,
      pages: pages,
    );
    rule._validateTemplates();
    return rule;
  }

  /// 从 JSON 文本解析（导入框直接粘贴时用）。
  static SourceRule parseJson(String text) {
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (error) {
      throw SourceRuleException('源 JSON 解析失败：${error.message}');
    }
    if (decoded is! Map) {
      throw const SourceRuleException('源 JSON 顶层必须是对象');
    }
    return parse(Map<String, dynamic>.from(decoded));
  }

  Map<String, dynamic> toJson() => {
        'schema': schema,
        'id': id,
        'name': name,
        if (homeUrl.isNotEmpty) 'homeUrl': homeUrl,
        if (headers.isNotEmpty) 'headers': headers,
        'search': search.toJson(),
        'detail': detail.toJson(),
        'pages': pages.toJson(),
      };

  // ---------------------------------------------------------------------------
  // 校验
  // ---------------------------------------------------------------------------

  static final RegExp _idPattern = RegExp(r'^[a-z0-9_]{1,64}$');
  static final RegExp _templatePattern = RegExp(r'\{\{(.*?)\}\}');

  static SearchRule _parseSearch(Map<String, dynamic> json) {
    final url = _requiredString(json, 'url').trim();
    if (url.isEmpty) throw const SourceRuleException('search.url 不能为空');
    final item = _requiredString(json, 'item').trim();
    if (item.isEmpty) throw const SourceRuleException('search.item 不能为空');
    final rule = SearchRule(
      url: url,
      item: item,
      id: _optionalString(json, 'id'),
      title: _optionalString(json, 'title'),
      cover: _optionalString(json, 'cover'),
      latest: _optionalString(json, 'latest'),
    );
    _checkRegex(rule.id, 'search.id');
    _checkRegex(rule.title, 'search.title');
    _checkRegex(rule.cover, 'search.cover');
    _checkRegex(rule.latest, 'search.latest');
    return rule;
  }

  static DetailRule _parseDetail(Map<String, dynamic> json) {
    final url = _requiredString(json, 'url').trim();
    if (url.isEmpty) throw const SourceRuleException('detail.url 不能为空');

    var chapters = const ChaptersRule();
    final chaptersJson = json['chapters'];
    if (chaptersJson != null) {
      if (chaptersJson is! Map) {
        throw const SourceRuleException('detail.chapters 必须是对象');
      }
      final map = Map<String, dynamic>.from(chaptersJson);
      final item = _optionalString(map, 'item')?.trim() ?? '';
      final chapterId = _optionalString(map, 'id')?.trim() ?? '';
      final chapterName = _optionalString(map, 'name')?.trim() ?? '';
      if (item.isNotEmpty) {
        if (chapterId.isEmpty) {
          throw const SourceRuleException('chapters.id 不能为空');
        }
        if (chapterName.isEmpty) {
          throw const SourceRuleException('chapters.name 不能为空');
        }
      }
      chapters = ChaptersRule(
        url: _optionalString(map, 'url')?.trim(),
        item: item,
        id: chapterId,
        name: chapterName,
      );
      _checkRegex(chapters.id, 'chapters.id');
      _checkRegex(chapters.name, 'chapters.name');
    }

    final rule = DetailRule(
      url: url,
      title: _optionalString(json, 'title'),
      cover: _optionalString(json, 'cover'),
      status: _optionalString(json, 'status'),
      author: _optionalString(json, 'author'),
      description: _optionalString(json, 'description'),
      latestChapter: _optionalString(json, 'latestChapter'),
      chapters: chapters,
    );
    _checkRegex(rule.title, 'detail.title');
    _checkRegex(rule.cover, 'detail.cover');
    _checkRegex(rule.status, 'detail.status');
    _checkRegex(rule.author, 'detail.author');
    _checkRegex(rule.description, 'detail.description');
    _checkRegex(rule.latestChapter, 'detail.latestChapter');
    return rule;
  }

  static PagesRule _parsePages(Map<String, dynamic> json) {
    final url = _requiredString(json, 'url').trim();
    if (url.isEmpty) throw const SourceRuleException('pages.url 不能为空');

    final rule = PagesRule(
      url: url,
      totalRegex: _optionalString(json, 'totalRegex'),
      baseRegex: _optionalString(json, 'baseRegex'),
      imageUrl: _optionalString(json, 'imageUrl'),
      item: _optionalString(json, 'item'),
      urlField: _optionalString(json, 'urlField'),
    );

    if (rule.usesSelector) {
      _checkRegex(rule.urlField, 'pages.urlField');
      return rule;
    }

    if (rule.totalRegex == null || rule.totalRegex!.trim().isEmpty) {
      throw const SourceRuleException('pages 规则缺少 totalRegex（或改用 item/urlField）');
    }
    if (rule.baseRegex == null || rule.baseRegex!.trim().isEmpty) {
      throw const SourceRuleException('pages 规则缺少 baseRegex（或改用 item/urlField）');
    }
    if (rule.imageUrl == null || rule.imageUrl!.trim().isEmpty) {
      throw const SourceRuleException('pages 规则缺少 imageUrl（或改用 item/urlField）');
    }
    _checkRegex(rule.totalRegex, 'pages.totalRegex');
    _checkRegex(rule.baseRegex, 'pages.baseRegex');
    return rule;
  }

  static Map<String, String> _parseHeaders(Object? value) {
    if (value == null) return const {};
    if (value is! Map) {
      throw const SourceRuleException('headers 必须是对象');
    }
    final headers = <String, String>{};
    for (final entry in value.entries) {
      if (entry.value is! String) {
        throw SourceRuleException('headers.${entry.key} 的值必须是字符串');
      }
      headers[entry.key.toString()] = entry.value as String;
    }
    return headers;
  }

  /// 检查规则里所有模板变量都是已知的。
  void _validateTemplates() {
    void check(String? template, String field) {
      if (template == null) return;
      for (final match in _templatePattern.allMatches(template)) {
        final name = match.group(1)!;
        final known = kRuleVariables.contains(name);
        if (!known) {
          throw SourceRuleException('$field 中的模板变量 {{$name}} 不受支持');
        }
      }
    }

    check(search.url, 'search.url');
    check(search.id, 'search.id');
    check(search.title, 'search.title');
    check(search.cover, 'search.cover');
    check(search.latest, 'search.latest');
    check(detail.url, 'detail.url');
    check(detail.title, 'detail.title');
    check(detail.cover, 'detail.cover');
    check(detail.status, 'detail.status');
    check(detail.author, 'detail.author');
    check(detail.description, 'detail.description');
    check(detail.latestChapter, 'detail.latestChapter');
    check(detail.chapters.url, 'detail.chapters.url');
    check(detail.chapters.id, 'detail.chapters.id');
    check(detail.chapters.name, 'detail.chapters.name');
    check(pages.url, 'pages.url');
    check(pages.imageUrl, 'pages.imageUrl');
  }

  static void _checkRegex(String? expression, String field) {
    if (expression == null || expression.trim().isEmpty) return;
    final selectors = RuleSelectors.parse(expression);
    final pattern = selectors.regex;
    if (pattern == null) return;
    try {
      RegExp(pattern);
    } on FormatException {
      throw SourceRuleException('$field 的正则不是合法的正则表达式：$pattern');
    }
  }

  static String _requiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw SourceRuleException('缺少字段 $key（应为非空字符串）');
    }
    return value;
  }

  static String? _optionalString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! String) {
      throw SourceRuleException('$key 必须是字符串');
    }
    return value;
  }

  static Map<String, dynamic> _requiredMap(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! Map) {
      throw SourceRuleException('缺少 $key 规则（应为对象）');
    }
    return Map<String, dynamic>.from(value);
  }
}

/// 源格式非法（[SourceRule.parse] 抛出的异常）。
class SourceRuleException implements Exception {
  /// 可直接展示给用户的中文说明。
  final String message;

  const SourceRuleException(this.message);

  @override
  String toString() => 'SourceRuleException($message)';
}
