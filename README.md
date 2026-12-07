# 漫库阅读器（Manku Reader）

纯阅读器版的 Android 漫画阅读器 + 它的完整源码。

- **下载**：去 [Releases](https://github.com/bilibilicsg/manku-reader/releases) 拿最新的 `manku-reader-<版本>.apk`
- **源码**：就在这个仓库里，`app/`（Flutter UI）+ `packages/mhk_source`（纯 Dart 源客户端）

包名 `com.bilibilicsg.manku.reader`，可以和完整版「漫库」一起安装。

## 下载与安装

1. 打开 [Releases](https://github.com/bilibilicsg/manku-reader/releases)，下载最新的 `manku-reader-*.apk`
2. 点开安装（首次会提示允许「安装未知来源应用」）
3. 打开后到「书架 → 本地」导入本地漫画，或到「我的 → 数据源」导入 JSON 数据源

| 版本 | 大小 | 说明 |
| --- | --- | --- |
| 0.9.0 | 53.6 MB | 首个公开版本 |

## 功能

- 本地漫画阅读：`zip` / `cbz` / 文件夹（图片），大压缩包流式读取不炸内存
- 自定义数据源：导入 JSON 源（格式见 `docs/source-format.md`）
- 翻页模式 / 条漫模式，双指缩放，断点续读，阅读历史
- 书架、搜索、详情页、章节列表（正序 / 倒序）
- 无内置漫画源，不提供任何漫画内容

## 源码结构

```
app/                  Flutter 应用
  lib/design/         主题、配色、品牌图标组件
  lib/data/           Repository（源能力探测、图片缓存）
  lib/state/          应用状态、书架/历史、数据源状态
  lib/storage/        本地持久化（SharedPreferences / 文件）
  lib/domain/         模型（漫画、书架、历史、本地漫画）
  lib/features/       页面（首页/发现/搜索/书架/详情/阅读器/本地/源管理）
packages/mhk_source/  纯 Dart 源客户端，不依赖 Flutter，可 dart test
docs/                源格式规范与示例
scripts/             构建辅助脚本
```

## 自己构建

需要 Flutter 3.27+、Android SDK 34、JDK 17。

```bash
cd app
flutter pub get

# 纯阅读器版（不带内置源，包名 com.bilibilicsg.manku.reader）
flutter build apk --release --dart-define=PURE_READER=true

# 完整版（带内置源）
flutter build apk --release --dart-define=PURE_READER=false
```

签名：仓库里没有密钥。构建时 `app/android/key.properties` 存在才会用正式签名，否则回退 debug 签名。

纯 Dart 包可以本机验证：

```bash
cd packages/mhk_source && dart pub get && dart test
```

## 数据源格式

`docs/source-format.md` 有完整说明，`docs/examples/` 有示例源。大体长这样：

```json
{
  "schema": 1,
  "id": "example",
  "name": "示例源",
  "homeUrl": "https://example.com",
  "search": { "url": "/search?q={key}&page={page}", "list": ".item", "title": "h3", "cover": "img@data-src", "link": "a@href" }
}
```

## 声明

本项目只是一个阅读器：不提供、不存储、不分发任何漫画内容。导入的数据源和漫画文件由使用者自行提供，使用前请自行确认内容的版权与站点条款。源码按现状提供，不保证可用性。
