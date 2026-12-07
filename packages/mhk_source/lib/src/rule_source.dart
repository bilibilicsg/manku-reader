/// 把用户导入的 [SourceRule] 适配成通用 [ComicSource]。
///
/// 所有解析逻辑都是 `static` 纯函数（传 HTML 字符串即可），网络客户端可注入，
/// 方便离线单测。相对 URL 一律以「当前页面 URL」为基准解析。
library;

import 'dart:convert';

import 'package:html/dom.dart' show Element;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import 'client.dart' show ManhuakuClient, ManhuakuException;
import 'models.dart';
import 'rule.dart';
import 'source.dart';

/// 按 [SourceRule] 抓取和解析站点的数据源实现。
class JsonRuleSource implements ComicSource {
  JsonRuleSource(this.rule, {http.Client? client}) : _http = client ?? http.Client();

  /// 该源使用的规则。
  final SourceRule rule;

  final http.Client _http;

  /// 请求超时时间。
  static const Duration requestTimeout = Duration(seconds: 20);

  @override
  String get id => rule.id;

  @override
  String get name => rule.name;

  @override
  String get homeUrl => rule.homeUrl;

  @override
  bool get supportsAuth => false;

  /// 声明式源没有镜像线路：空列表表示图片直接用原地址。
  @override
  Future<List<SourceLine>> sourceLines() async => const <SourceLine>[];

  @override
  Future<List<ComicSummary>> search(String keyword, {int page = 1}) async {
    final url = buildUrl(
      rule.search.url,
      {'key': keyword, 'page': '$page'},
      base: rule.homeUrl,
    );
    final html = await _getText(Uri.parse(url));
    return parseSearch(html, rule, pageUrl: url);
  }

  @override
  Future<ComicDetail> comic(String comicId) async {
    final detailUrl = buildUrl(rule.detail.url, {'id': comicId}, base: rule.homeUrl);
    final detailHtml = await _getText(Uri.parse(detailUrl));
    final detail = parseDetail(detailHtml, rule, pageUrl: detailUrl, comicId: comicId);

    final chaptersRule = rule.detail.chapters;
    final chaptersTemplate = chaptersRule.url;
    List<Chapter> chapters;
    if (chaptersTemplate != null && chaptersTemplate.trim().isNotEmpty) {
      final latest = parseLatestChapter(detailHtml, rule.detail, pageUrl: detailUrl) ?? '';
      final chaptersUrl = buildUrl(
        chaptersTemplate,
        {'id': comicId, 'latestChapter': latest},
        base: detailUrl,
      );
      final chaptersHtml = await _getText(Uri.parse(chaptersUrl));
      chapters = parseChapters(
        chaptersHtml,
        chaptersRule,
        pageUrl: chaptersUrl,
        comicId: comicId,
      );
    } else {
      chapters = parseChapters(
        detailHtml,
        chaptersRule,
        pageUrl: detailUrl,
        comicId: comicId,
      );
    }

    return ComicDetail(
      id: comicId,
      title: detail.title,
      status: detail.status,
      author: detail.author,
      description: detail.description,
      cover: detail.cover,
      chapters: chapters,
    );
  }

  @override
  Future<ChapterPages> pages(String comicId, String chapterId) async {
    final url = buildUrl(
      rule.pages.url,
      {'id': comicId, 'chapterId': chapterId},
      base: rule.homeUrl,
    );
    final html = await _getText(Uri.parse(url));
    return parsePages(html, rule.pages, pageUrl: url);
  }

  // ---------------------------------------------------------------------------
  // 纯解析函数（fixture 单测入口）
  // ---------------------------------------------------------------------------

  /// 解析搜索结果页。
  static List<ComicSummary> parseSearch(
    String htmlText,
    SourceRule rule, {
    required String pageUrl,
  }) {
    final root = _root(htmlText);
    final results = <ComicSummary>[];
    final seen = <String>{};
    for (final element in root.querySelectorAll(rule.search.item)) {
      final vars = _elementVars(element);
      final comicId = _evaluate(element, rule.search.id, vars);
      if (comicId == null || comicId.trim().isEmpty) continue;
      if (!seen.add(comicId)) continue;
      final cover = _evaluate(element, rule.search.cover, vars);
      results.add(
        ComicSummary(
          id: comicId,
          title: _evaluate(element, rule.search.title, vars) ?? '',
          cover: _absolute(cover, pageUrl),
          latest: _evaluate(element, rule.search.latest, vars) ?? '',
        ),
      );
    }
    return results;
  }

  /// 解析详情页（章节列表由 [parseChapters] 单独解析）。
  static ComicDetail parseDetail(
    String htmlText,
    SourceRule rule, {
    required String pageUrl,
    required String comicId,
  }) {
    final root = _root(htmlText);
    final detail = rule.detail;
    String? value(String? expression) => _evaluate(root, expression, const {});

    final cover = value(detail.cover);
    return ComicDetail(
      id: comicId,
      title: value(detail.title) ?? '',
      status: value(detail.status) ?? '',
      author: value(detail.author) ?? '',
      description: value(detail.description) ?? '',
      cover: _absolute(cover, pageUrl),
      chapters: const <Chapter>[],
    );
  }

  /// 取详情页里的最新章节链接（用于章节目录页 URL）。
  static String? parseLatestChapter(
    String htmlText,
    DetailRule detail, {
    required String pageUrl,
  }) {
    final root = _root(htmlText);
    final value = _evaluate(root, detail.latestChapter, const {});
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }

  /// 解析章节列表：按文档顺序、id 去重，index 从 1 开始。
  static List<Chapter> parseChapters(
    String htmlText,
    ChaptersRule chapters, {
    required String pageUrl,
    String? comicId,
  }) {
    final root = _root(htmlText);
    final itemTemplate =
        chapters.item.trim().isEmpty ? 'a[href*=chapter]' : chapters.item;
    final item = itemTemplate.contains('{{')
        ? _substitute(itemTemplate, {'id': comicId ?? ''})
        : itemTemplate;
    final results = <Chapter>[];
    final seen = <String>{};
    for (final element in root.querySelectorAll(item)) {
      final vars = {
        ..._elementVars(element),
        if (comicId != null) 'id': comicId,
      };
      final chapterId = _evaluate(element, chapters.id, vars);
      if (chapterId == null || chapterId.trim().isEmpty) continue;
      if (!seen.add(chapterId)) continue;
      final name = _evaluate(element, chapters.name, vars) ?? element.text.trim();
      results.add(Chapter(id: chapterId, name: name, index: results.length + 1));
    }
    return results;
  }

  /// 解析章节图片页。
  static ChapterPages parsePages(
    String htmlText,
    PagesRule pages, {
    required String pageUrl,
  }) {
    if (pages.usesSelector) {
      final root = _root(htmlText);
      final images = <String>[];
      for (final element in root.querySelectorAll(pages.item!)) {
        final raw = _evaluate(element, pages.urlField, const {});
        if (raw == null || raw.trim().isEmpty) continue;
        images.add(_absolute(raw, pageUrl));
      }
      if (images.isEmpty) throw const ManhuakuException('解析不到图片列表');
      return ChapterPages(total: images.length, baseUrl: '', images: images);
    }

    final totalMatch = RegExp(pages.totalRegex!, multiLine: true).firstMatch(htmlText);
    final total = int.tryParse(totalMatch?.group(1) ?? '');
    if (total == null || total <= 0) {
      throw const ManhuakuException('解析不到章节总页数');
    }

    final baseMatch = RegExp(pages.baseRegex!, multiLine: true).firstMatch(htmlText);
    final base = baseMatch == null ? '' : _joinGroups(baseMatch);
    if (base.isEmpty) throw const ManhuakuException('解析不到图片 base URL');

    final template = pages.imageUrl ?? '{{base}}{{index}}.webp';
    final images = <String>[
      for (var index = 1; index <= total; index++)
        _absolute(_substitute(template, {'base': base, 'index': '$index'}), pageUrl),
    ];
    return ChapterPages(total: total, baseUrl: base, images: images);
  }

  /// 按模板拼 URL；相对地址以 [base]（当前页或首页）为基准解析。
  static String buildUrl(
    String template,
    Map<String, String> vars, {
    String? base,
  }) {
    final resolved = _substitute(template, vars);
    final uri = Uri.tryParse(resolved);
    if (uri == null) throw SourceRuleException('URL 模板无法解析：$resolved');
    if (uri.hasScheme) return uri.toString();
    if (base == null || base.trim().isEmpty) {
      throw ManhuakuException('相对 URL 需要源提供 homeUrl：$resolved');
    }
    final baseUri = Uri.tryParse(base.trim());
    if (baseUri == null) throw ManhuakuException('homeUrl 不合法：$base');
    return baseUri.resolveUri(uri).toString();
  }

  // ---------------------------------------------------------------------------
  // 内部工具
  // ---------------------------------------------------------------------------

  Future<String> _getText(Uri uri) async {
    final headers = <String, String>{
      'User-Agent': ManhuakuClient.mobileUserAgent,
      'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'Accept-Language': 'zh-CN,zh;q=0.9',
      'Accept-Encoding': 'identity',
      if (rule.homeUrl.isNotEmpty) 'Referer': rule.homeUrl,
      ...rule.headers,
    };
    http.Response response;
    try {
      response = await _http.get(uri, headers: headers).timeout(requestTimeout);
    } on Exception catch (error) {
      throw ManhuakuException('请求失败：$uri（$error）');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ManhuakuException(
        'HTTP ${response.statusCode}：$uri',
        statusCode: response.statusCode,
      );
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  static Element _root(String htmlText) {
    final document = html_parser.parse(htmlText);
    return document.documentElement!;
  }

  static Map<String, String> _elementVars(Element element) => {
        'href': element.attributes['href'] ?? '',
        'text': element.text,
      };

  /// 解析一条选择器表达式，返回取值（不合法/取不到时返回 null）。
  static String? _evaluate(
    Element root,
    String? expression,
    Map<String, String> vars,
  ) {
    if (expression == null || expression.trim().isEmpty) return null;
    final selectors = RuleSelectors.parse(expression);
    final item = selectors.item;
    String? value;

    if (item == null) {
      value = _valueOf(root, selectors.attr);
    } else if (_isTemplateRef(item)) {
      final name = RegExp(r'^\{\{(.+?)\}\}$').firstMatch(item)!.group(1)!;
      if (name == 'href') {
        value = root.attributes['href'];
      } else if (name == 'text') {
        value = root.text;
      } else {
        value = vars[name];
      }
    } else if (item.contains('{{')) {
      final element = root.querySelector(_substitute(item, vars));
      value = element == null ? null : _valueOf(element, selectors.attr);
    } else {
      final element = item == 'self' ? root : root.querySelector(item);
      value = element == null ? null : _valueOf(element, selectors.attr);
    }

    if (value == null) return null;
    var result = value.trim();

    final pattern = selectors.regex;
    if (pattern != null) {
      final match = RegExp(pattern, multiLine: true).firstMatch(result);
      if (match == null) return null;
      result = (match.groupCount >= 1 ? match.group(1) : match.group(0)) ?? '';
    }
    return result;
  }

  static bool _isTemplateRef(String value) =>
      RegExp(r'^\{\{(.+?)\}\}$').hasMatch(value);

  /// 从元素上取值：attr 为空或 `text` 时取文本，否则取对应属性。
  static String? _valueOf(Element element, String? attr) {
    if (attr == null || attr.isEmpty || attr == 'text') {
      return element.text;
    }
    // `@background-image` / `@style` 取 style 属性，方便再配 `#url\(...\)` 抽地址。
    if (attr == 'background-image' || attr == 'background' || attr == 'style') {
      return element.attributes['style'];
    }
    return element.attributes[attr];
  }

  static String _joinGroups(Match match) {
    final buffer = StringBuffer();
    for (var group = 1; group <= match.groupCount; group++) {
      final part = match.group(group);
      if (part != null && part.isNotEmpty) buffer.write(part);
    }
    if (buffer.isEmpty && match.groupCount == 0) return match.group(0) ?? '';
    return buffer.toString();
  }

  static String _substitute(String template, Map<String, String> vars) {
    var result = template;
    for (final entry in vars.entries) {
      var value = entry.value;
      if (entry.key == 'key') value = Uri.encodeQueryComponent(value);
      result = result.replaceAll('{{${entry.key}}}', value);
    }
    return result;
  }

  static String _absolute(String? value, String pageUrl) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return '';
    final uri = Uri.tryParse(text);
    if (uri == null) return text;
    if (uri.hasScheme) return uri.toString();
    final base = Uri.tryParse(pageUrl);
    if (base == null) return text;
    return base.resolveUri(uri).toString();
  }
}
