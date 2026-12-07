# mhk_source

漫库 App 的数据源包：HTML 解析、网络客户端与多数据源抽象。

- `ManhuakuClient`：漫画库（manhuaku.com.cn）客户端，HTML 解析都是静态纯函数，便于用
  `test/fixtures/**` 做离线单测。
- `ComicSource`：通用数据源接口；`ManhuakuSource` 是漫画库的适配实现。
- `SourceRegistry`：按 id 注册 / 查找数据源，默认内置 `manhuaku`，查不到时回退默认源。

```dart
final registry = SourceRegistry();
final source = registry.byId('manhuaku');
final results = await source.search('海贼王');
```

## 如何接入一个新数据源

1. **先看协议**：在 `lib/src/` 下新增该站点的客户端（参考 `client.dart`），把网络与 HTML
   解析分开；解析写成 `static` 纯函数，签名只接收 HTML 字符串，方便 fixture 单测。
2. **复用模型**：直接使用 `models.dart` 里的 `ComicSummary` / `ComicDetail` / `Chapter` /
   `ChapterPages` / `SourceLine` 等，**不要新增或改字段**（App 层按这些字段渲染，改字段会连带改 App）。
3. **实现 `ComicSource`**（`lib/src/source.dart`）：
   - `id`：稳定唯一，注册表键；
   - `name` / `homeUrl`：展示用；
   - `supportsAuth`：是否支持登录；
   - `search(keyword, {int page})`：`page` 从 1 开始，返回当页结果；
   - `comic(comicId)`：详情 + **完整章节表**（很多站详情页只显示最近几话，需要额外抓目录页），
     章节 `index` 从 1 起、按阅读顺序正序；
   - `pages(comicId, chapterId)`：`ChapterPages.baseUrl + images` 必须能拼出可直接下载的
     绝对 URL（相对路径也行，但 App 会把 `images[x]` 当最终地址；若图床要按线路拼接，
     自行在实现里拼好）；
   - `sourceLines()`：图片线路；站点接口失败时应返回内置兜底线路而不是抛错。
4. **按需实现可选能力接口**（不实现就不能用对应页面）：
   - `FilterableSource`：`categories(ComicFilter)` / `ranking()` / `updates()` / `categoryTags()`；
   - `HomeSource`：`homeSections()` / `newsList()` / `newsDetail(slug)`；
   - `AuthSource`：`captcha()` / `login(...)`，登录成功把 `Set-Cookie` 拼成 `k=v; k2=v2`。
5. **注册**：把实现注册进 `SourceRegistry`（默认构造已注册漫画库；多源时在 App 组装处
   `registry.register(XxxSource())` 即可，调用方只依赖 `ComicSource`）。
6. **写测试**：在 `test/` 下加 `fixtures/<站点>/…` 的裁剪样本 + 解析单测；网络路径用
   `package:http/testing.dart` 的 `MockClient` 断言请求 URL/方法/请求体，不要打真实站点。
7. **约定**：请求一律带移动浏览器 UA、20s 超时、失败重试 2 次（共 3 次）；非 200 抛
   `ManhuakuException(message, statusCode:)`（其它源可复用该异常类型，App 已按它处理错误）。
