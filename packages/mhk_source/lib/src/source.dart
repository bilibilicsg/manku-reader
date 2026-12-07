/// 通用漫画数据源抽象。
///
/// App 层只依赖 [ComicSource]，具体站点（如漫画库）通过实现这些接口接入；
/// [SourceRegistry] 负责按 id 注册和查找，后续新增数据源不需要改调用方。
library;

import 'client.dart';
import 'models.dart';

/// 每个数据源都必须提供的基础能力。
abstract class ComicSource {
  /// 稳定且唯一的源 id（注册表键，例如 `manhuaku`）。
  String get id;

  /// 展示给用户的名字。
  String get name;

  /// 站点首页地址。
  String get homeUrl;

  /// 是否支持登录（验证码 + 账号密码）。
  bool get supportsAuth;

  /// 搜索，[page] 从 1 开始。
  Future<List<ComicSummary>> search(String keyword, {int page = 1});

  /// 作品详情（含完整章节表）。
  Future<ComicDetail> comic(String comicId);

  /// 章节图片列表。
  Future<ChapterPages> pages(String comicId, String chapterId);

  /// 图片线路（CDN 镜像）列表。
  Future<List<SourceLine>> sourceLines();
}

/// 可选能力：分类筛选、排行榜、最近更新、标签集合。
abstract interface class FilterableSource {
  /// 按 [ComicFilter] 筛选作品。
  Future<List<ComicSummary>> categories(ComicFilter filter);

  /// 站点排行榜。
  Future<List<ComicSummary>> ranking();

  /// 最近更新。
  Future<List<ComicSummary>> updates();

  /// 分类页可用的标签集合。
  Future<List<CategoryTag>> categoryTags();
}

/// 可选能力：首页分区与资讯。
abstract interface class HomeSource {
  /// 首页分区（区块标题 + 作品列表）。
  Future<List<HomeSection>> homeSections();

  /// 资讯列表。
  Future<List<NewsItem>> newsList();

  /// 资讯详情。
  Future<NewsDetail> newsDetail(String slug);
}

/// 可选能力：验证码与登录。
abstract interface class AuthSource {
  /// 获取验证码（id 用于登录时回传）。
  Future<Captcha> captcha();

  /// 登录；成功后 [LoginResult.cookies] 为 `k=v; k2=v2` 形式。
  Future<LoginResult> login({
    required String email,
    required String password,
    required String captchaId,
    required String captcha,
  });

  /// 注册；站点不会自动登录，成功后应提示用户切换回登录表单。
  Future<LoginResult> register({
    required String nickname,
    required String email,
    required String password,
  });
}

/// 漫画库数据源：把 [ManhuakuClient] 适配到通用接口。
class ManhuakuSource
    implements ComicSource, FilterableSource, HomeSource, AuthSource {
  ManhuakuSource({ManhuakuClient? client}) : _client = client ?? ManhuakuClient();

  /// 注册表里漫画库的默认 id。
  static const String defaultId = 'manhuaku';

  final ManhuakuClient _client;

  @override
  String get id => defaultId;

  @override
  String get name => '漫画库';

  @override
  String get homeUrl => 'https://www.manhuaku.com.cn/';

  @override
  bool get supportsAuth => true;

  @override
  Future<List<ComicSummary>> search(String keyword, {int page = 1}) =>
      _client.search(keyword, page: page);

  @override
  Future<ComicDetail> comic(String comicId) => _client.comic(comicId);

  @override
  Future<ChapterPages> pages(String comicId, String chapterId) =>
      _client.pages(comicId, chapterId);

  @override
  Future<List<SourceLine>> sourceLines() => _client.sourceLines();

  @override
  Future<List<ComicSummary>> categories(ComicFilter filter) =>
      _client.categories(filter);

  @override
  Future<List<ComicSummary>> ranking() => _client.ranking();

  @override
  Future<List<ComicSummary>> updates() => _client.updates();

  @override
  Future<List<CategoryTag>> categoryTags() => _client.categoryTags();

  @override
  Future<List<HomeSection>> homeSections() => _client.homeSections();

  @override
  Future<List<NewsItem>> newsList() => _client.newsList();

  @override
  Future<NewsDetail> newsDetail(String slug) => _client.newsDetail(slug);

  @override
  Future<Captcha> captcha() => _client.captcha();

  @override
  Future<LoginResult> login({
    required String email,
    required String password,
    required String captchaId,
    required String captcha,
  }) =>
      _client.login(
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
      _client.register(
        nickname: nickname,
        email: email,
        password: password,
      );
}

/// 数据源注册表，默认内置漫画库。
///
/// App 通过 [byId] 取源；查不到时回退到 [defaultSource]，因此调用方无需
/// 关心具体站点。
class SourceRegistry {
  SourceRegistry({bool registerDefaults = true}) {
    if (registerDefaults) register(ManhuakuSource());
  }

  final Map<String, ComicSource> _sources = <String, ComicSource>{};

  /// 注册数据源；id 重复抛 [ArgumentError]。
  void register(ComicSource source) {
    if (_sources.containsKey(source.id)) {
      throw ArgumentError.value(source.id, 'source.id', '数据源 id 已注册');
    }
    _sources[source.id] = source;
  }

  /// 按 id 查找；查不到回退到 [defaultSource]。
  ComicSource byId(String id) => _sources[id] ?? defaultSource;

  /// 按注册顺序返回全部数据源（不可修改）。
  List<ComicSource> get all => List<ComicSource>.unmodifiable(_sources.values);

  /// 默认数据源：优先漫画库，否则第一个注册的源。
  ComicSource get defaultSource {
    final source = _sources[ManhuakuSource.defaultId];
    if (source != null) return source;
    if (_sources.isEmpty) {
      throw StateError('没有注册任何数据源');
    }
    return _sources.values.first;
  }
}
