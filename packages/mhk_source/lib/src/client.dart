import 'dart:convert';

import 'package:html/dom.dart' show Element, Node;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import 'models.dart';

/// 源接口契约。实现见 ManhuakuClient。
abstract interface class ManhuakuApi {
  Future<List<ComicSummary>> search(String keyword, {int page = 1});

  Future<ComicDetail> comic(String comicId);

  Future<ChapterPages> pages(String comicId, String chapterId);

  Future<List<SourceLine>> sourceLines();
}

/// 站点扩展能力：分类筛选、排行榜、更新、首页分区、资讯、账号。
///
/// 单独成接口，避免给旧实现（测试里的 FakeApi）增加必实现方法。
abstract interface class ManhuakuExtras {
  /// GET /categories?category=&tag=&status=&page=
  Future<List<ComicSummary>> categories(ComicFilter filter);

  /// GET /rankings（榜单，取全部卡片）
  Future<List<ComicSummary>> ranking();

  /// GET /updates（最近更新）
  Future<List<ComicSummary>> updates();

  /// 首页分区（GET /，按 h2/区块标题 + 卡片）
  Future<List<HomeSection>> homeSections();

  /// GET /news 列表
  Future<List<NewsItem>> newsList();

  /// GET /news/<slug>
  Future<NewsDetail> newsDetail(String slug);

  /// GET /captcha → {id, text}
  Future<Captcha> captcha();

  /// POST /login（JSON: email/password/rememberMe/captchaId/captcha）
  Future<LoginResult> login({
    required String email,
    required String password,
    required String captchaId,
    required String captcha,
  });

  /// POST /register（JSON: nickname/email/password/confirmPwd/emailCode）
  ///
  /// 注册成功后站点不会自动登录，[LoginResult.message] 为「注册成功，请登录」。
  Future<LoginResult> register({
    required String nickname,
    required String email,
    required String password,
  });

  /// 分类页的标签集合（解析 /categories 的 tag 链接）。
  Future<List<CategoryTag>> categoryTags();
}

class ManhuakuException implements Exception {
  final String message;
  final int? statusCode;

  const ManhuakuException(this.message, {this.statusCode});

  @override
  String toString() =>
      'ManhuakuException($message${statusCode == null ? '' : ', status=$statusCode'})';
}

/// manhuaku.com.cn 客户端。
///
/// 实现要求（与 Python 参考实现一致）：
/// - base: https://www.manhuaku.com.cn
/// - search: GET /search?query=<kw>&page=<n>
/// - comic:  GET /comic/<id>.html
/// - 章节表：从最新章节页 `.drawer-list` 抓全量（详情页只有最近 12 话）
/// - pages:  GET /chapter/<comicId>-<chapterId>.html
///           `var totalPages = parseInt('N');`
///           `var imgBaseUrl = '...' + ('<uuid>' || '标题') + '/';`
/// - lines:  GET /api/source-lines/1
///
/// HTML 解析全部抽成静态纯函数，便于用 fixture 单测。
class ManhuakuClient implements ManhuakuApi, ManhuakuExtras {
  ManhuakuClient({
    String baseUrl = 'https://www.manhuaku.com.cn',
    http.Client? httpClient,
  })  : _baseUrl = _normalizeBase(baseUrl),
        _http = httpClient ?? http.Client();

  /// 普通 Android 移动浏览器 UA。
  static const String mobileUserAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  static const Duration requestTimeout = Duration(seconds: 20);

  /// 总尝试次数（首次 + 重试 2 次）。
  static const int maxAttempts = 3;

  /// 接口不可用时的内置线路（顺序与站点默认一致）。
  static const List<SourceLine> fallbackSourceLines = [
    SourceLine(
      id: 3,
      name: 'us2',
      url: 'https://us2.manhuaku.com.cn',
      isDefault: true,
    ),
    SourceLine(id: 1, name: 'image1', url: 'https://image1.manhuaku.com.cn'),
    SourceLine(id: 2, name: 'us1', url: 'https://us1.manhuaku.com.cn'),
    SourceLine(id: 4, name: 'image3', url: 'https://image3.manhuaku.com.cn'),
  ];

  final String _baseUrl;
  final http.Client _http;

  @override
  Future<List<ComicSummary>> search(String keyword, {int page = 1}) async {
    final uri = Uri.parse('$_baseUrl/search').replace(queryParameters: {
      'query': keyword,
      'page': '$page',
    });
    return parseSearchResults(await _getText(uri));
  }

  @override
  Future<ComicDetail> comic(String comicId) async {
    final detailUri = Uri.parse('$_baseUrl/comic/$comicId.html');
    final detailHtml = await _getText(detailUri);
    final detail = parseComicDetail(detailHtml, comicId);
    final latestPath = parseLatestChapterPath(detailHtml);
    if (latestPath == null) return detail;

    final chaptersHtml = await _getText(_resolve(latestPath));
    final chapters = parseChapters(chaptersHtml, comicId);
    return ComicDetail(
      id: detail.id,
      title: detail.title,
      status: detail.status,
      author: detail.author,
      type: detail.type,
      updated: detail.updated,
      description: detail.description,
      cover: detail.cover,
      chapters: chapters,
    );
  }

  @override
  Future<ChapterPages> pages(String comicId, String chapterId) async {
    final uri = Uri.parse('$_baseUrl/chapter/$comicId-$chapterId.html');
    return parseChapterPages(await _getText(uri));
  }

  @override
  Future<List<SourceLine>> sourceLines() async {
    try {
      final body = await _getText(Uri.parse('$_baseUrl/api/source-lines/1'));
      final lines = parseSourceLines(body);
      if (lines.isNotEmpty) return lines;
    } on Exception {
      // 线路接口不是关键路径，失败时回退到内置线路。
    }
    return List<SourceLine>.of(fallbackSourceLines);
  }

  /// 请求并返回 UTF-8 文本；网络/超时/5xx 重试，共 [maxAttempts] 次。
  Future<String> _getText(Uri uri) async {
    Object? lastError;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        final response =
            await _http.get(uri, headers: _headers).timeout(requestTimeout);
        if (response.statusCode == 200) {
          return utf8.decode(response.bodyBytes, allowMalformed: true);
        }
        final error = ManhuakuException(
          'HTTP ${response.statusCode}: $uri',
          statusCode: response.statusCode,
        );
        if (response.statusCode >= 400 && response.statusCode < 500) {
          throw error;
        }
        lastError = error;
      } on ManhuakuException catch (error) {
        final code = error.statusCode;
        if (code != null && code >= 400 && code < 500) rethrow;
        lastError = error;
      } catch (error) {
        lastError = error;
      }
      if (attempt < maxAttempts - 1) {
        await Future<void>.delayed(Duration(milliseconds: 600 * (attempt + 1)));
      }
    }
    if (lastError is ManhuakuException) throw lastError;
    throw ManhuakuException('请求失败: $uri ($lastError)');
  }

  static Map<String, String> get _headers => const {
        'User-Agent': mobileUserAgent,
        'Accept':
            'text/html,application/xhtml+xml,application/json,image/webp,*/*',
        'Accept-Language': 'zh-CN,zh;q=0.9',
        'Accept-Encoding': 'identity',
      };

  Uri _resolve(String pathOrUrl) {
    final parsed = Uri.tryParse(pathOrUrl);
    if (parsed != null && parsed.hasScheme) return parsed;
    if (pathOrUrl.startsWith('/')) return Uri.parse('$_baseUrl$pathOrUrl');
    return Uri.parse('$_baseUrl/$pathOrUrl');
  }

  static String _normalizeBase(String base) {
    var value = base.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  // ---------------------------------------------------------------------------
  // HTML / JSON 纯解析函数（fixture 可单测）
  // ---------------------------------------------------------------------------

  /// 搜索页：`a.book` → id / title / cover / latest，保持网页顺序。
  static List<ComicSummary> parseSearchResults(String htmlText) {
    final document = html_parser.parse(htmlText);
    final results = <ComicSummary>[];
    for (final link in document.querySelectorAll('a.book')) {
      final href = link.attributes['href'] ?? '';
      final match = RegExp(r'/comic/([^/?#]+)\.html').firstMatch(href);
      if (match == null) continue;
      final thumb = link.querySelector('.thumb');
      final headingText = _cleanText(link.querySelector('h3')?.text);
      final title = headingText.isNotEmpty
          ? headingText
          : _cleanText(thumb?.attributes['aria-label']);
      var cover = _backgroundUrl(thumb?.attributes['style'] ?? '');
      if (cover.isEmpty) {
        cover = thumb?.querySelector('img')?.attributes['src']?.trim() ?? '';
      }
      results.add(ComicSummary(
        id: match.group(1)!,
        title: title,
        cover: cover,
        latest: _cleanText(thumb?.attributes['data-title']),
      ));
    }
    return results;
  }

  /// 详情页正文（不含章节列表，章节另取阅读页抽屉）。
  static ComicDetail parseComicDetail(String htmlText, String comicId) {
    final document = html_parser.parse(htmlText);
    final meta = <String, String>{};
    for (final paragraph in document.querySelectorAll('.profile-meta p')) {
      final keyNode = paragraph.querySelector('b');
      if (keyNode == null) continue;
      final rawKey = keyNode.text;
      final key = _cleanText(rawKey).replaceFirst(RegExp(r'[：:]$'), '');
      final fullText = paragraph.text;
      final value = fullText.startsWith(rawKey)
          ? fullText.substring(rawKey.length)
          : fullText;
      meta[key] = _cleanText(value);
    }

    var cover = '';
    final ogImage = document.querySelector('meta[property="og:image"]');
    if (ogImage != null) cover = ogImage.attributes['content']?.trim() ?? '';
    if (cover.isEmpty) {
      final coverNode = document.querySelector('.cover');
      cover = _backgroundUrl(coverNode?.attributes['style'] ?? '');
    }

    return ComicDetail(
      id: comicId,
      title: _cleanText(
              document.querySelector('.profile-title h1')?.text)
          .replaceAll(RegExp(r'\s+'), ' '),
      status: _cleanText(document.querySelector('.profile-title span')?.text),
      author: meta['作者'] ?? '',
      type: meta['类型'] ?? '',
      updated: meta['更新'] ?? '',
      description: _cleanText(document.querySelector('.profile-desc')?.text),
      cover: cover,
    );
  }

  /// 详情页「最新章节」链接，用于拉取完整目录。
  static String? parseLatestChapterPath(String htmlText) {
    final document = html_parser.parse(htmlText);
    final href = document.querySelector('.profile-latest a')?.attributes['href'];
    final value = href?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  /// 阅读页抽屉 `.drawer-list`：全量章节，正序去重，index 从 1。
  static List<Chapter> parseChapters(String htmlText, String comicId) {
    final document = html_parser.parse(htmlText);
    final container = document.querySelector('.drawer-list');
    if (container == null) return const [];
    final pattern =
        RegExp('/chapter/${RegExp.escape(comicId)}-(\\d+)\\.html');
    final seen = <String>{};
    final chapters = <Chapter>[];
    for (final anchor in container.querySelectorAll('a[href]')) {
      final match = pattern.firstMatch(anchor.attributes['href'] ?? '');
      if (match == null) continue;
      final id = match.group(1)!;
      if (!seen.add(id)) continue;
      chapters.add(Chapter(
        id: id,
        name: _cleanText(anchor.text),
        index: chapters.length + 1,
      ));
    }
    return chapters;
  }

  /// 阅读页：totalPages + imgBaseUrl → images[1..N]；解析失败兜底扫 data-src。
  static ChapterPages parseChapterPages(String htmlText) {
    final totalMatch = RegExp(
      r"totalPages\s*=\s*parseInt\(\s*'(\d+)'\s*\)",
    ).firstMatch(htmlText);
    final baseMatch = RegExp(r"imgBaseUrl\s*=\s*([^;]+);").firstMatch(htmlText);

    if (totalMatch != null && baseMatch != null) {
      final total = int.parse(totalMatch.group(1)!);
      final base = resolveImageBaseUrl(baseMatch.group(1)!);
      return ChapterPages(
        total: total,
        baseUrl: base,
        images: [for (var i = 1; i <= total; i++) '$base$i.webp'],
      );
    }

    final fallback = RegExp(
      r'''data-src="(https?://[^"]+\.(?:webp|jpg|jpeg|png))"''',
      caseSensitive: false,
    ).allMatches(htmlText).map((m) => m.group(1)!).toList();
    if (fallback.isEmpty) {
      throw const ManhuakuException('解析不到图片列表');
    }
    return ChapterPages(
      total: fallback.length,
      baseUrl: '',
      images: fallback,
    );
  }

  /// 把 JS 字符串拼接表达式还原成字符串：`'A' + ('B' || 'C') + '/'` → `AB/`。
  static String resolveImageBaseUrl(String expression) {
    final withOr = expression.replaceAllMapped(
      RegExp(r"\('([^']*)'\s*\|\|\s*'[^']*'\)"),
      (match) => "'${match.group(1)}'",
    );
    final buffer = StringBuffer();
    for (final match in RegExp(r"'([^']*)'").allMatches(withOr)) {
      buffer.write(match.group(1));
    }
    final base = buffer.toString();
    if (base.isNotEmpty && !base.endsWith('/')) return '$base/';
    return base;
  }

  /// `/api/source-lines/1` → 线路列表（过滤 disabled，默认线路优先，再按 sort）。
  static List<SourceLine> parseSourceLines(String jsonText) {
    Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException {
      return const [];
    }
    if (decoded is! Map) return const [];
    final data = decoded['data'];
    if (data is! Map) return const [];
    final rawLines = data['lines'];
    if (rawLines is! List) return const [];

    final enabled = <Map<String, dynamic>>[];
    for (final item in rawLines) {
      if (item is! Map) continue;
      final line = <String, dynamic>{};
      for (final entry in item.entries) {
        line['${entry.key}'] = entry.value;
      }
      if (line['enabled'] == false) continue;
      enabled.add(line);
    }

    enabled.sort((a, b) {
      final aDefault = a['isDefault'] == true ? 0 : 1;
      final bDefault = b['isDefault'] == true ? 0 : 1;
      if (aDefault != bDefault) return aDefault.compareTo(bDefault);
      final aSort = (a['sort'] as num?)?.toInt() ?? 0;
      final bSort = (b['sort'] as num?)?.toInt() ?? 0;
      return aSort.compareTo(bSort);
    });

    return [
      for (final line in enabled)
        SourceLine(
          id: (line['id'] as num?)?.toInt() ?? 0,
          name: _lineName(line),
          url: (line['url'] as String? ?? '').replaceAll(RegExp(r'/+$'), ''),
          isDefault: line['isDefault'] == true,
        ),
    ];
  }

  static String _lineName(Map<String, dynamic> line) {
    final name = _cleanText(line['name'] as String?);
    if (name.isNotEmpty) return name;
    final url = line['url'] as String? ?? '';
    return Uri.tryParse(url)?.host ?? url;
  }

  static String _backgroundUrl(String style) {
    final match =
        RegExp(r"""url\(\s*['"]?([^'")]+)""").firstMatch(style);
    return match?.group(1)?.trim() ?? '';
  }

  static String _cleanText(String? text) =>
      (text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

  // ---- ManhuakuExtras -----------------------------------------------------

  @override
  Future<List<ComicSummary>> categories(ComicFilter filter) async {
    final query = filter.toQuery();
    final uri = Uri.parse('$_baseUrl/categories')
        .replace(queryParameters: query.isEmpty ? null : query);
    return parseBookCards(await _getText(uri));
  }

  @override
  Future<List<ComicSummary>> ranking() async =>
      parseRanking(await _getText(Uri.parse('$_baseUrl/rankings')));

  @override
  Future<List<ComicSummary>> updates() async =>
      parseBookCards(await _getText(Uri.parse('$_baseUrl/updates')));

  @override
  Future<List<HomeSection>> homeSections() async =>
      parseHomeSections(await _getText(Uri.parse('$_baseUrl/')));

  @override
  Future<List<NewsItem>> newsList() async =>
      parseNewsList(await _getText(Uri.parse('$_baseUrl/news')));

  @override
  Future<NewsDetail> newsDetail(String slug) async {
    final uri = Uri.parse('$_baseUrl/news/$slug.html');
    return parseNewsDetail(await _getText(uri), slug);
  }

  @override
  Future<Captcha> captcha() async =>
      parseCaptcha(await _getText(Uri.parse('$_baseUrl/captcha')));

  @override
  Future<LoginResult> login({
    required String email,
    required String password,
    required String captchaId,
    required String captcha,
  }) async {
    final uri = Uri.parse('$_baseUrl/login');
    final payload = jsonEncode({
      'email': email,
      'password': password,
      'rememberMe': true,
      'captchaId': captchaId,
      'captcha': captcha,
    });
    http.Response response;
    try {
      response = await _http
          .post(uri, headers: _jsonHeaders, body: payload)
          .timeout(requestTimeout);
    } on Exception catch (error) {
      throw ManhuakuException('登录请求失败: $error');
    }
    final bodyText = utf8.decode(response.bodyBytes, allowMalformed: true);
    final cookies = parseSetCookieHeader(response.headers['set-cookie']);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ManhuakuException(
        _jsonMessage(bodyText) ?? 'HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }
    return parseLoginResult(bodyText, cookies: cookies);
  }

  @override
  Future<LoginResult> register({
    required String nickname,
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim();
    if (!_emailPattern.hasMatch(trimmedEmail)) {
      return const LoginResult(success: false, message: '邮箱格式不正确');
    }
    if (password.length < 6) {
      return const LoginResult(success: false, message: '密码至少 6 位');
    }
    final uri = Uri.parse('$_baseUrl/register');
    // 站点未启用邮箱验证码，confirmPwd 直接复制 password。
    final payload = jsonEncode({
      'nickname': nickname.trim(),
      'email': trimmedEmail,
      'password': password,
      'confirmPwd': password,
      'emailCode': '',
    });
    http.Response response;
    try {
      response = await _http
          .post(uri, headers: _jsonHeaders, body: payload)
          .timeout(requestTimeout);
    } on Exception catch (error) {
      throw ManhuakuException('注册请求失败: $error');
    }
    final bodyText = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ManhuakuException(
        _jsonMessage(bodyText) ?? 'HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }
    final result = parseLoginResult(bodyText);
    if (result.success) {
      return const LoginResult(success: true, message: '注册成功，请登录');
    }
    return LoginResult(
      success: false,
      message: result.message == '登录失败' ? '注册失败' : result.message,
    );
  }

  @override
  Future<List<CategoryTag>> categoryTags() async =>
      parseCategoryTags(await _getText(Uri.parse('$_baseUrl/categories')));

  static Map<String, String> get _jsonHeaders => {
        ..._headers,
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

  /// 注册前的本地邮箱格式校验（与服务端提示保持一致）。
  static final RegExp _emailPattern =
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// 分类/更新页与搜索页同构：都是 `a.book` 卡片。
  static List<ComicSummary> parseBookCards(String htmlText) =>
      parseSearchResults(htmlText);

  /// 排行榜页：优先取 `a.book.rank-card` 网格，按 id 去重；
  /// 若页面只有榜单行，则退化为解析 `a.rank-row` 等链接。
  static List<ComicSummary> parseRanking(String htmlText) {
    final cards = _dedupeCards(parseSearchResults(htmlText));
    if (cards.isNotEmpty) return cards;

    final doc = html_parser.parse(htmlText);
    final fallback = <ComicSummary>[];
    for (final anchor in doc.querySelectorAll('a[href]')) {
      final id = _comicId(anchor.attributes['href']);
      if (id == null) continue;
      final title = _cleanText(
        anchor.querySelector('strong')?.text ??
            anchor.querySelector('h1')?.text ??
            anchor.text,
      );
      if (title.isEmpty) continue;
      final cover = _backgroundUrl(
        anchor.querySelector('i[style]')?.attributes['style'] ?? '',
      );
      final latest =
          _cleanText(anchor.querySelector('em')?.text ?? _latestOf(anchor));
      fallback.add(ComicSummary(
        id: id,
        title: title,
        cover: cover,
        latest: latest,
      ));
    }
    return _dedupeCards(fallback);
  }

  static const String _homeCardSelector = 'article.home-comic-card, '
      'article.home-update-item, .home-mini-grid article, '
      '.home-ranking-list li, article.home-category-card, '
      'article.home-topic-card';

  /// 首页分区：跳过导航/推荐图/指南/FAQ/资讯等没有漫画卡片的区块。
  static List<HomeSection> parseHomeSections(String htmlText) {
    final doc = html_parser.parse(htmlText);
    final sections = <HomeSection>[];
    for (final section in doc.querySelectorAll('section.home-section')) {
      final heading = section.querySelector('.home-section-head h2') ??
          section.querySelector('h2');
      final title = _cleanText(heading?.text);
      if (title.isEmpty) continue;
      final subtitle =
          _cleanText(section.querySelector('.home-section-head p')?.text);
      final items = <ComicSummary>[];
      final seen = <String>{};
      for (final card in section.querySelectorAll(_homeCardSelector)) {
        if (_insideInactiveTab(card)) continue;
        for (final item in _parseHomeCards(card)) {
          if (!seen.add(item.id)) continue;
          items.add(item);
        }
      }
      if (items.isEmpty) continue;
      sections.add(HomeSection(
        title: title,
        subtitle: subtitle,
        items: items,
      ));
    }
    return sections;
  }

  /// 一个卡片容器 → 作品列表；题材/专题卡一卡挂多个作品，逐个展开。
  static List<ComicSummary> _parseHomeCards(Element container) {
    final isSectionLink = container.classes.contains('home-category-card') ||
        container.classes.contains('home-topic-card');
    if (!isSectionLink) {
      final item = _parseHomeCard(container);
      return item == null ? const <ComicSummary>[] : [item];
    }
    final items = <ComicSummary>[];
    for (final anchor in container.querySelectorAll('a[href]')) {
      final id = _comicId(anchor.attributes['href']);
      if (id == null) continue;
      final title = _cleanText(anchor.text);
      if (title.isEmpty) continue;
      items.add(ComicSummary(id: id, title: title));
    }
    return items;
  }

  static ComicSummary? _parseHomeCard(Element container) {
    final anchors = <Element>[
      if (container.localName == 'a') container,
      ...container.querySelectorAll('a[href]'),
    ];
    Element? comicAnchor;
    String? id;
    for (final anchor in anchors) {
      id = _comicId(anchor.attributes['href']);
      if (id != null) {
        comicAnchor = anchor;
        break;
      }
    }
    if (comicAnchor == null || id == null) return null;

    var title = _cleanText(container.querySelector('h3')?.text);
    if (title.isEmpty) title = _cleanText(comicAnchor.text);
    if (title.isEmpty) return null;

    var cover =
        container.querySelector('img[src]')?.attributes['src']?.trim() ?? '';
    if (cover.isEmpty) {
      for (final element in container.querySelectorAll('[style]')) {
        cover = _backgroundUrl(element.attributes['style'] ?? '');
        if (cover.isNotEmpty) break;
      }
    }
    return ComicSummary(
      id: id,
      title: title,
      cover: cover,
      latest: _latestOf(container),
    );
  }

  static String _latestOf(Element container) {
    final dataTitle =
        _cleanText(container.querySelector('[data-title]')?.attributes['data-title']);
    if (dataTitle.isNotEmpty) return dataTitle;
    final chapter = _cleanText(container.querySelector('.home-update-chapter')?.text);
    if (chapter.isNotEmpty) return chapter;
    final score = _cleanText(container.querySelector('em')?.text);
    if (score.isNotEmpty) return score;
    for (final span in container.querySelectorAll('span')) {
      if (span.classes.contains('home-mini-cover') ||
          span.classes.contains('work')) {
        continue;
      }
      final text = _cleanText(span.text);
      if (text.isEmpty || RegExp(r'^\d+$').hasMatch(text)) continue;
      return text;
    }
    return '';
  }

  static bool _insideInactiveTab(Element element) {
    Node? node = element.parent;
    while (node != null) {
      if (node is Element && node.classes.contains('tab-panel')) {
        return !node.classes.contains('active');
      }
      node = node.parent;
    }
    return false;
  }

  static List<NewsItem> parseNewsList(String htmlText) {
    final doc = html_parser.parse(htmlText);
    final items = <NewsItem>[];
    for (final card in doc.querySelectorAll('article.article-card')) {
      final anchor = card.querySelector('a.article-card-cover[href]') ??
          card.querySelector('h2 a[href]') ??
          card.querySelector('a[href]');
      final slug = _newsSlug(anchor?.attributes['href']);
      if (slug == null) continue;
      items.add(NewsItem(
        slug: slug,
        title: _cleanText(card.querySelector('h2')?.text),
        date: _cleanText(card.querySelector('time')?.text),
        cover: card
                .querySelector('.article-card-cover img')
                ?.attributes['src']
                ?.trim() ??
            '',
        summary: _cleanText(card.querySelector('.article-card-body p')?.text),
      ));
    }
    return items;
  }

  static NewsDetail parseNewsDetail(String htmlText, String slug) {
    final doc = html_parser.parse(htmlText);
    var title = _cleanText(doc.querySelector('.article-detail-head h1')?.text);
    if (title.isEmpty) {
      final pageTitle = _cleanText(doc.querySelector('title')?.text);
      title = pageTitle.split(' - ').first;
    }
    final time = doc.querySelector('.article-detail-head time') ??
        doc.querySelector('time[datetime]');
    var date = _cleanText(time?.text).replaceFirst(RegExp(r'^发布于\s*'), '');
    if (date.isEmpty) {
      date = (time?.attributes['datetime'] ?? '').split('T').first;
    }

    var cover =
        doc.querySelector('.article-hero-image img')?.attributes['src']?.trim() ??
            '';
    if (cover.isEmpty) {
      cover = doc
              .querySelector('meta[property="og:image"]')
              ?.attributes['content']
              ?.trim() ??
          '';
    }

    final paragraphs = <String>[];
    for (final element
        in doc.querySelectorAll('.article-body p, .article-body li')) {
      final text = _cleanText(element.text);
      if (text.isNotEmpty) paragraphs.add(text);
    }

    final images = <String>[];
    for (final img in doc.querySelectorAll('.article-body img[src]')) {
      final src = img.attributes['src']?.trim() ?? '';
      if (src.isNotEmpty && !images.contains(src)) images.add(src);
    }

    return NewsDetail(
      slug: slug,
      title: title,
      date: date,
      cover: cover,
      paragraphs: paragraphs,
      images: images,
    );
  }

  static List<CategoryTag> parseCategoryTags(String htmlText) {
    final doc = html_parser.parse(htmlText);
    final tags = <CategoryTag>[];
    final seen = <int>{};
    for (final anchor in doc.querySelectorAll('a[href]')) {
      final id = _tagId(anchor.attributes['href']);
      if (id == null || !seen.add(id)) continue;
      final name = _cleanText(anchor.text);
      if (name.isEmpty) continue;
      tags.add(CategoryTag(id: id, name: name));
    }
    return tags;
  }

  static Captcha parseCaptcha(String jsonText) {
    Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException {
      throw const ManhuakuException('验证码响应不是 JSON');
    }
    if (decoded is! Map) {
      throw const ManhuakuException('验证码响应格式错误');
    }
    final id = '${decoded['id'] ?? ''}'.trim();
    final text = '${decoded['text'] ?? ''}'.trim();
    if (id.isEmpty || text.isEmpty) {
      throw const ManhuakuException('验证码响应缺少 id/text');
    }
    return Captcha(id: id, text: text);
  }

  /// 响应 body 里的 Set-Cookie 合成 `k=v; k2=v2`，跳过属性项。
  static String parseSetCookieHeader(String? header) {
    if (header == null || header.trim().isEmpty) return '';
    final pairs = <String>[];
    final seen = <String>{};
    const attributes = {
      'expires',
      'path',
      'domain',
      'max-age',
      'samesite',
      'secure',
      'httponly',
      'priority',
      'version',
      'comment',
    };
    final pattern = RegExp(r'(?:^|,)\s*([^=;,\s]+)=([^;]*)');
    for (final match in pattern.allMatches(header)) {
      final name = match.group(1)!.trim();
      final value = match.group(2)!.trim();
      if (name.isEmpty || attributes.contains(name.toLowerCase())) continue;
      if (!seen.add(name)) continue;
      pairs.add('$name=$value');
    }
    return pairs.join('; ');
  }

  static LoginResult parseLoginResult(String jsonText, {String cookies = ''}) {
    Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException {
      throw const ManhuakuException('登录响应不是 JSON');
    }
    if (decoded is! Map) {
      throw const ManhuakuException('登录响应格式错误');
    }
    final success = decoded['success'] == true;
    var message = decoded['message'] is String
        ? _cleanText(decoded['message'] as String)
        : '';
    final captchaRequired = decoded['captchaRequired'] == true;
    if (message.isEmpty) {
      if (captchaRequired) {
        message = '需要验证码';
      } else if (!success) {
        message = '登录失败';
      }
    }
    return LoginResult(success: success, message: message, cookies: cookies);
  }

  static String? _jsonMessage(String jsonText) {
    try {
      final decoded = jsonDecode(jsonText);
      if (decoded is Map && decoded['message'] is String) {
        final message = _cleanText(decoded['message'] as String);
        if (message.isNotEmpty) return message;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  static List<ComicSummary> _dedupeCards(Iterable<ComicSummary> cards) {
    final result = <ComicSummary>[];
    final seen = <String>{};
    for (final card in cards) {
      if (card.id.isEmpty || !seen.add(card.id)) continue;
      result.add(card);
    }
    return result;
  }

  static String? _comicId(String? href) =>
      RegExp(r'/comic/([^/?#]+)\.html').firstMatch(href ?? '')?.group(1);

  static String? _newsSlug(String? href) =>
      RegExp(r'/news/([^/?#]+)\.html').firstMatch(href ?? '')?.group(1);

  static int? _tagId(String? href) {
    final match = RegExp(r'[?&]tag=(\d+)').firstMatch(href ?? '');
    return match == null ? null : int.tryParse(match.group(1)!);
  }
}
