# 0.8.0 · 双版本 + 用户自导源 · 架构契约

> owner: lead。所有 teammate 以本文件为准；接口签名不许自行改动，需要改先告诉 lead。

## 目标

1. 「我的」页：删掉「关于漫库」「版本」两行；「设置」移到「导入书架与历史」下面（顺序：导出 → 导入 → 设置）。
2. 新增**纯阅读器版本**：不内置任何数据源，用户可以导入/删除/切换源。
3. 正式版（内置漫画库）同样支持导入源，内置源只是预置项，可停用。

## 双版本

| 版本 | flavor | applicationId | dart-define | 内置源 |
|---|---|---|---|---|
| 漫库 | `full` | `com.bilibilicsg.manku` | 无 | 漫画库 |
| 漫库阅读器 | `reader` | `com.bilibilicsg.manku.reader` | `PURE_READER=true` | 无 |

```dart
// app/lib/config/build_config.dart（lead 负责）
const bool kPureReader = bool.fromEnvironment('PURE_READER', defaultValue: false);
const String kAppLabel = kPureReader ? '漫库阅读器' : '漫库';
```

## 源的分层（本次核心改造）

```
用户导入 JSON ──> SourceRule（解析+校验）
                      │
                      ▼
                 JsonRuleSource  ──implements──> ComicSource
漫画库（内置）  ──── ManhuakuSource ──implements──> ComicSource / FilterableSource / HomeSource / AuthSource

SourceManager (ChangeNotifier) ── 持有 registry + 当前激活源 + 持久化
        │
        ▼  implements SourceProvider { ComicSource? get activeSource; }
ComicRepository(provider) ── 所有页面只认 repository
```

### packages/mhk_source 新增（source-dev）

```dart
// lib/src/rule.dart
enum RuleVar { key, page, id, chapterId, base, index, latestChapter, href }

class RuleSelectors {            // 一组取值规则
  final String? item;            // 元素选择器（可空表示整页）
  final String? text;            // 取文本
  final String? attr;            // 取属性名
  final String? regex;           // 对结果再跑正则，取第 1 捕获组
}

class SearchRule { final String url; final String item;
  final String? id, title, cover, latest; }   // 模板字符串

class ChaptersRule { final String? url; final String item;
  final String id, name; }

class DetailRule { final String url; final String? title, cover, status, author,
  description, latestChapter; final ChaptersRule chapters; }

class PagesRule { final String url;
  final String? totalRegex, baseRegex, imageUrl;   // 方案 A：正则
  final String? item, urlField;                     // 方案 B：选择器
}

class SourceRule {
  final int schema; final String id, name, homeUrl;
  final Map<String,String> headers;
  final SearchRule search; final DetailRule detail; final PagesRule pages;
  Map<String,dynamic> toJson();
  static SourceRule parse(Map<String,dynamic> json); // 抛 SourceRuleException
}

class SourceRuleException implements Exception { final String message; }

// lib/src/rule_source.dart
class JsonRuleSource implements ComicSource {
  JsonRuleSource(this.rule, {http.Client? client});
  final SourceRule rule;
  // sourceLines() 返回 const [] —— 表示“无镜像线路，图片用原地址”
}
```

模板语法：`{{key}} {{page}} {{id}} {{chapterId}} {{base}} {{index}} {{latestChapter}}`。
选择器语法见 `docs/source-format.md`（`@attr`、`#regex`、`@background-image#url\('([^']+)'\)`）。
相对 URL 以当前页面 URL 为基准解析。全部解析函数必须是 `static` 纯函数，便于 fixture 单测。

**必须交付**：`test/rule_parse_test.dart`（校验/非法输入）、`test/rule_source_test.dart`（用
`docs/examples/manhuaku.json` + fixture 页面跑通 search/detail/chapters/pages），
`docs/examples/manhuaku.json`（漫画库的官方示例源，能真的搜到东西）。

### App 层（lead 负责）

```dart
// app/lib/data/source_provider.dart
abstract interface class SourceProvider { ComicSource? get activeSource; }

// app/lib/storage/source_store.dart
class SourceStore {            // SharedPreferences: key 'sources.v2'
  Future<List<SourceRule>> loadRules();
  Future<void> saveRules(List<SourceRule> rules);
  Future<String?> loadActiveId();
  Future<void> saveActiveId(String? id);
  Future<Set<String>> loadDisabledIds();
  Future<void> saveDisabledIds(Set<String> ids);
}

// app/lib/state/source_state.dart
class SourceState extends ChangeNotifier implements SourceProvider {
  SourceState({required SourceStore store, bool includeBuiltIn = !kPureReader});
  bool get ready;
  List<ComicSource> get sources;         // 已注册的（含内置）
  ComicSource? get activeSource;
  String? get activeId;
  bool hasSourceId(String id);           // 书架里的源是否还在
  Future<void> init();
  Future<ImportResult> importFromJson(String text);  // 粘贴或读文件都走这里
  Future<void> remove(String id);        // 内置源不能删，只能停用
  Future<void> setActive(String id);
  Future<void> setEnabled(String id, bool enabled);
}
class ImportResult { final bool ok; final String message; final SourceRule? rule; }
```

`ComicRepository` 改造（lead）：

```dart
ComicRepository({required SourceProvider provider, http.Client? client, ImageDiskCache? disk});
ComicSource? get source;                 // provider.activeSource
bool get hasSource;
T? capability<T extends Object>();       // source is T ? source as T : null
// 以下方法在无源时抛 NoSourceException（带中文 message）
search / comic / pages / sourceLines
// lines()：源返回空列表时表示“无镜像”，resolveImageUrl 原样返回 URL，fetchImage 直连
```

## 页面改造（各自 scope）

### ui-dev — `app/lib/features/sources/`、`features/profile/`、`features/settings/`、`features/reader/`、`features/detail/`

1. **「我的」页**（现有 `profile_page.dart`）：
   - 删除「关于漫库」「版本」两个 `_MenuTile`（连带 `_showAbout`）。
   - 顺序改为：导出书架与历史 → 导入书架与历史 → 设置。
   - 登录卡：`repository.capability<AuthSource>() == null` 时不渲染（纯阅读器版没有登录）。
   - 新增「数据源」入口（放在「设置」上面）：显示当前源名，未导入时显示「未导入数据源」，点进 SourcePage。
2. **`features/sources/source_page.dart`（新）**：源列表（名称、id、内置标记、启用开关、当前激活高亮）+「导入源」+ 点击「设为当前」+ 长按/更多删除（内置源只能停用）。
3. **`features/sources/source_import_page.dart`（新）**：两个入口——「从文件导入」（file_picker，json）+「粘贴 JSON」文本框；导入后 `SourceState.importFromJson`，成功显示源名与 id，失败显示 `SourceRuleException.message`。附「查看格式说明」折叠说明。
4. **`features/sources/no_source_view.dart`（新）**：统一空态组件，标题「还没有数据源」、说明一句、按钮「导入源」。
5. **阅读器/详情**：`NoSourceException` 或 `repository.hasSource == false` → 显示 `NoSourceView`；书架里的作品若源已删除，提示「该作品的数据源已删除」。
6. **设置页**：「图源线路」区块只在 `repository.source` 支持线路（`repository.hasLines == true`）时显示；纯阅读器版隐藏线路测速。

### discover-dev — `app/lib/features/{home,discover,search,categories,news}/`

1. 把所有 `repository.extras` 改为能力检查：`repository.capability<HomeSource>()`、
   `repository.capability<FilterableSource>()`；为 null 时该区块整块隐藏，不要显示报错。
2. 首页 `home_page.dart`：无 `HomeSource` 时显示「当前源不支持首页推荐」+ 搜索框快捷入口（不显示错误页）。
3. 发现页 `discover_page.dart`：无 extras 时只保留搜索框 + 分类入口（若有 FilterableSource），否则显示引导去导入源。
4. 搜索页：无源 → `NoSourceView`（import 见 ui-dev 的组件，先按签名 `NoSourceView({required VoidCallback onImport})` 对接，文件可能还没落地，用相对 import `../sources/no_source_view.dart`）。
5. 资讯页同样按能力隐藏入口。

### infra-dev — `app/android/`、`.github/`、`scripts/`

1. `app/android/app/build.gradle` 加 `flavorDimensions "edition"` + productFlavors `full` / `reader`（applicationId 见上表，`resValue "string","app_name"`）。
2. `AndroidManifest.xml` 的 `android:label` 改 `@string/app_name`；`scripts/patch_android.py` 同步。
3. workflow：`flutter test` + 两个 flavor 各 build 一次 release APK，artifact 名
   `manku-full-apk-<n>`、`manku-reader-apk-<n>`；reader 构建带 `--dart-define=PURE_READER=true`。
4. 版本 0.8.0+13。

## 提交与协作

- teammate 不能跑 bash/git：改完文件后 `send_message` 给 lead，写清楚改了哪些文件、给 lead 的验证命令。
- lead 负责 `git add/commit/push`、CI、`flutter analyze` 报错回传。
- 每个任务的写文件范围见共享任务里的 `write_scopes`；越界改动一律回退。
