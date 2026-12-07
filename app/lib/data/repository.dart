import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:mhk_source/mhk_source.dart';

import 'image_disk_cache.dart';
import 'source_provider.dart';

/// 线路测速结果。
class LineSpeed {
  final int lineId;
  final String name;
  final int ms;
  final bool alive;

  const LineSpeed({
    required this.lineId,
    required this.name,
    required this.ms,
    required this.alive,
  });

  String get label => alive ? '${ms}ms' : '超时';
}

/// 把数据源包装成 App 层仓库：源选择、线路测速、图片下载（线路轮换/磁盘缓存）。
///
/// 所有页面只依赖本类；具体站点通过 [SourceProvider] 注入，纯阅读器版没有源时
/// 各方法抛 [NoSourceException]，UI 显示「导入源」空态。
class ComicRepository {
  ComicRepository({
    SourceProvider? provider,
    ManhuakuApi? api,
    http.Client? client,
    ImageDiskCache? disk,
  })  : _provider = provider ?? _ApiProvider(api ?? ManhuakuClient()),
        _client = client ?? http.Client(),
        _disk = disk ?? ImageDiskCache();

  final SourceProvider _provider;
  final http.Client _client;
  final ImageDiskCache _disk;

  /// 兼容旧代码/测试：直接用 [ManhuakuApi] 时取它。
  ManhuakuApi get api {
    final s = source;
    if (s is _ApiSourceAdapter) return s.api;
    throw StateError('当前数据源不是内置漫画库');
  }

  /// 站点扩展能力（分类/资讯/登录）；旧接口，新代码请用 [capability]。
  ManhuakuExtras get extras {
    final e = capability<ManhuakuExtras>();
    if (e != null) return e;
    throw StateError('当前数据源不支持扩展能力');
  }

  /// 当前激活的数据源；没有源时为 null。
  ComicSource? get source => _provider.activeSource;

  /// 是否已导入/内置了可用的源。
  bool get hasSource => source != null;

  /// 当前源是否提供镜像线路（纯阅读器导入的源通常没有）。
  bool get hasLines => hasSource && _provider.supportsLines;

  /// 取当前源的可选能力，例如 `capability<HomeSource>()`；不支持返回 null。
  T? capability<T extends Object>() {
    final s = source;
    if (s is T) return s as T;
    return null;
  }

  ComicSource _requireSource() {
    final s = source;
    if (s == null) throw const NoSourceException();
    return s;
  }

  /// 请求图片时带的头（UA/Referer 等，由数据源提供）。
  Map<String, String> get _imageHeaders => {
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/131 Mobile Safari/537.36',
        ..._provider.imageHeaders,
      };

  // ---------------------------------------------------------------- 线路

  List<SourceLine>? _lines;
  String? _linesForSource;

  int _preferredLineId = 0;
  List<LineSpeed> _lineSpeeds = const [];

  /// 最近一次测速结果（可在设置页展示）。
  List<LineSpeed> get lineSpeeds => _lineSpeeds;

  /// 测速选出的最快线路；0 表示尚未测出。
  int get preferredLineId => _preferredLineId;

  DateTime? _lastSpeedTestAt;
  Duration _speedTestTtl = const Duration(seconds: 60);

  static String _base(String url) => url.replaceAll(RegExp(r'/$'), '');

  static const _fallbackLines = [
    SourceLine(id: 3, name: '备用1', url: 'https://us2.manhuaku.com.cn', isDefault: true),
    SourceLine(id: 1, name: '主线路', url: 'https://image1.manhuaku.com.cn'),
    SourceLine(id: 2, name: '备用2', url: 'https://us1.manhuaku.com.cn'),
    SourceLine(id: 4, name: '备用3', url: 'https://image3.manhuaku.com.cn'),
  ];

  Future<List<SourceLine>> lines({bool refresh = false}) async {
    final s = _requireSource();
    // 换源后缓存作废
    if (_linesForSource != s.id) {
      _lines = null;
      _linesForSource = s.id;
      _preferredLineId = 0;
      _lastSpeedTestAt = null;
    }
    if (_lines != null && !refresh) return _lines!;
    try {
      final list = await s.sourceLines();
      // 源不提供镜像线路时返回空列表，图片直接用源给的地址。
      _lines = list;
    } catch (_) {
      _lines = s is _ApiSourceAdapter ? _fallbackLines : const [];
    }
    return _lines!;
  }

  final Map<String, Uint8List> _imageCache = <String, Uint8List>{};
  final List<String> _cacheOrder = <String>[];
  final Map<String, Future<Uint8List>> _inflight = {};
  static const int _cacheLimit = 80;

  /// 同一页在不同线路下路径相同，按路径缓存，切线路也能命中。
  String _cacheKey(String url) {
    final i = url.indexOf('/mh/');
    return i >= 0 ? url.substring(i) : url;
  }

  /// 带内存 LRU + 请求合并的图片下载（同一页重复进入/并发预取都不重复下载）。
  Future<Uint8List> fetchImageCached(String url, {int lineId = 0}) {
    final key = _cacheKey(url);
    final hit = _imageCache[key];
    if (hit != null) return Future.value(hit);
    final running = _inflight[key];
    if (running != null) return running;
    final future = () async {
      final cached = await _disk.read(url);
      final Uint8List bytes =
          cached ?? await fetchImage(url, lineId: lineId);
      if (cached == null) {
        _disk.write(url, bytes);
      }
      _imageCache[key] = bytes;
      _cacheOrder.add(key);
      while (_cacheOrder.length > _cacheLimit) {
        _imageCache.remove(_cacheOrder.removeAt(0));
      }
      return bytes;
    }();
    _inflight[key] = future;
    return future.whenComplete(() => _inflight.remove(key));
  }

  /// 预取相邻页（翻页模式用）。
  Future<void> prefetch(List<String> urls,
      {int lineId = 0, int around = 0, int ahead = 2}) async {
    final from = around + 1;
    final to = (around + 1 + ahead).clamp(0, urls.length);
    for (var i = from; i < to; i++) {
      try {
        await fetchImageCached(urls[i], lineId: lineId);
      } catch (_) {
        // 预取失败不影响阅读，翻到该页时会重试。
      }
    }
  }

  /// 后台按并发 3 预取整话：翻到后面基本是秒开，回滑也不会重新下载。
  Future<void> prefetchChapter(List<String> urls,
      {int lineId = 0, int concurrency = 3}) async {
    var next = 0;
    Future<void> worker() async {
      while (next < urls.length) {
        final i = next++;
        try {
          await fetchImageCached(urls[i], lineId: lineId);
        } catch (_) {
          // 单页失败忽略，真正翻到时会重试。
        }
      }
    }

    final workers = concurrency.clamp(1, 6);
    await Future.wait(List.generate(workers, (_) => worker()));
  }

  /// 每次访问章节前调用：距上次测速超过 [ttl]（或被强制）才真正测，
  /// 否则直接复用 60 秒内的结果，避免每张图都测一遍。
  Future<List<LineSpeed>> maybeSpeedTest({
    List<String> probeUrls = const [],
    bool force = false,
    Duration? ttl,
  }) {
    if (!hasLines) return Future.value(const []);
    final interval = ttl ?? _speedTestTtl;
    final last = _lastSpeedTestAt;
    if (!force && last != null && DateTime.now().difference(last) < interval) {
      return Future.value(_lineSpeeds);
    }
    return speedTest(probeUrls: probeUrls);
  }

  /// 并发测速：每条线路用同一张真实图片（没有就给个路径）各拉一次，
  /// 记录首包耗时；5xx/超时视为不可用。结果按「可用优先、延迟升序」排序，
  /// 并自动记住最快线路供后续下载使用。
  Future<List<LineSpeed>> speedTest({
    List<String> probeUrls = const [],
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final ls = await lines();
    if (ls.isEmpty) return const [];
    final paths = probeUrls
        .map((u) => Uri.parse(u).path)
        .where((p) => p.isNotEmpty)
        .take(1)
        .toList();
    final probes = paths.isEmpty ? const ['/'] : paths;

    final results = await Future.wait(ls.map((line) async {
      var best = -1;
      var alive = false;
      for (final path in probes) {
        final sw = Stopwatch()..start();
        try {
          final r = await _client
              .get(Uri.parse('${_base(line.url)}$path'),
                  headers: _imageHeaders)
              .timeout(timeout);
          sw.stop();
          if (r.statusCode < 500 && r.bodyBytes.isNotEmpty) {
            alive = true;
            if (best < 0 || sw.elapsedMilliseconds < best) {
              best = sw.elapsedMilliseconds;
            }
          }
        } catch (_) {
          sw.stop();
        }
      }
      return LineSpeed(
        lineId: line.id,
        name: line.name,
        ms: best < 0 ? 9999 : best,
        alive: alive,
      );
    }));

    results.sort((a, b) {
      if (a.alive != b.alive) return a.alive ? -1 : 1;
      return a.ms.compareTo(b.ms);
    });
    _lineSpeeds = List.unmodifiable(results);
    _lastSpeedTestAt = DateTime.now();
    final fastest = results.where((r) => r.alive);
    _preferredLineId = fastest.isEmpty ? 0 : fastest.first.lineId;
    return _lineSpeeds;
  }

  // ---------------------------------------------------------------- 源接口

  Future<List<ComicSummary>> search(String keyword, {int page = 1}) =>
      _requireSource().search(keyword, page: page);

  Future<ComicDetail> comic(String comicId) => _requireSource().comic(comicId);

  Future<ChapterPages> pages(String comicId, String chapterId) =>
      _requireSource().pages(comicId, chapterId);

  /// 选一条线路拼图片 URL；lineId=0 表示自动（默认线路）。
  /// 源没有镜像线路时原样返回。
  Future<String> resolveImageUrl(String url, {int lineId = 0}) async {
    if (!hasLines) return url;
    final ls = await lines();
    if (ls.isEmpty) return url;
    SourceLine? pick;
    if (lineId != 0) {
      for (final l in ls) {
        if (l.id == lineId) pick = l;
      }
    }
    if (lineId == 0 && _preferredLineId != 0) {
      for (final l in ls) {
        if (l.id == _preferredLineId) pick = l;
      }
    }
    pick ??= ls.firstWhere((l) => l.isDefault, orElse: () => ls.first);
    return _swapHost(url, pick.url);
  }

  /// 下载图片：先按 lineId，失败后依次尝试其它线路。
  Future<Uint8List> fetchImage(String url, {int lineId = 0}) async {
    final ls = await lines();
    if (ls.isEmpty) {
      // 无镜像线路：直接抓源给的地址。
      final r = await _client
          .get(Uri.parse(url), headers: _imageHeaders)
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 200 && r.bodyBytes.length > 200) return r.bodyBytes;
      throw ManhuakuException('图片下载失败: HTTP ${r.statusCode}');
    }
    final ordered = <SourceLine>[];
    if (lineId == 0 && _preferredLineId != 0) {
      for (final l in ls) {
        if (l.id == _preferredLineId) ordered.add(l);
      }
    }
    for (final l in ls) {
      if (l.id == lineId && !ordered.contains(l)) ordered.add(l);
    }
    ordered.addAll(ls.where((l) => !ordered.contains(l)));
    final path = Uri.parse(url).path;
    Object? last;
    for (final l in ordered) {
      try {
        final r = await _client
            .get(Uri.parse(_base(l.url) + path), headers: _imageHeaders)
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 200 && r.bodyBytes.length > 200) {
          return r.bodyBytes;
        }
        last = 'HTTP ${r.statusCode}';
      } catch (e) {
        last = e;
      }
    }
    _lastSpeedTestAt = null; // 全部线路都失败，下次访问重新测速
    throw ManhuakuException('图片下载失败: $last');
  }

  static String _swapHost(String url, String lineBase) {
    final u = Uri.parse(url);
    return lineBase.replaceAll(RegExp(r'/$'), '') + u.path +
        (u.hasQuery ? '?${u.query}' : '');
  }
}

/// 固定返回一个源；用于内置源与测试。
class _ApiProvider implements SourceProvider {
  _ApiProvider(ManhuakuApi api) : _source = _ApiSourceAdapter(api);

  final _ApiSourceAdapter _source;

  @override
  ComicSource? get activeSource => _source;

  @override
  bool get supportsLines => true;

  @override
  Map<String, String> get imageHeaders =>
      {'Referer': 'https://www.manhuaku.com.cn/'};
}

/// 把旧的 [ManhuakuApi]（漫画库客户端）适配成 [ComicSource]，兼容既有测试。
class _ApiSourceAdapter
    implements ComicSource, FilterableSource, HomeSource, AuthSource {
  _ApiSourceAdapter(this.api);

  final ManhuakuApi api;

  ManhuakuExtras? get _extras => api is ManhuakuExtras ? api as ManhuakuExtras : null;

  @override
  String get id => 'manhuaku';

  @override
  String get name => '漫画库';

  @override
  String get homeUrl => 'https://www.manhuaku.com.cn/';

  @override
  bool get supportsAuth => _extras != null;

  @override
  Future<List<ComicSummary>> search(String keyword, {int page = 1}) =>
      api.search(keyword, page: page);

  @override
  Future<ComicDetail> comic(String comicId) => api.comic(comicId);

  @override
  Future<ChapterPages> pages(String comicId, String chapterId) =>
      api.pages(comicId, chapterId);

  @override
  Future<List<SourceLine>> sourceLines() => api.sourceLines();

  @override
  Future<List<ComicSummary>> categories(ComicFilter filter) =>
      _extras!.categories(filter);

  @override
  Future<List<ComicSummary>> ranking() => _extras!.ranking();

  @override
  Future<List<ComicSummary>> updates() => _extras!.updates();

  @override
  Future<List<CategoryTag>> categoryTags() => _extras!.categoryTags();

  @override
  Future<List<HomeSection>> homeSections() => _extras!.homeSections();

  @override
  Future<List<NewsItem>> newsList() => _extras!.newsList();

  @override
  Future<NewsDetail> newsDetail(String slug) => _extras!.newsDetail(slug);

  @override
  Future<Captcha> captcha() => _extras!.captcha();

  @override
  Future<LoginResult> login({
    required String email,
    required String password,
    required String captchaId,
    required String captcha,
  }) =>
      _extras!.login(
        email: email,
        password: password,
        captchaId: captchaId,
        captcha: captcha,
      );

  @override
  Future<LoginResult> register({
    required String nickname,
    required String email,
    required String password,
  }) =>
      _extras!.register(nickname: nickname, email: email, password: password);
}
