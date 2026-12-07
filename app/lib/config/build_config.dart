/// 构建期开关。CI 用 `--dart-define=PURE_READER=true` 出「纯阅读器」版本。
library;

/// 是否为纯阅读器版本：不预置任何数据源，用户自行导入。
const bool kPureReader = bool.fromEnvironment('PURE_READER');

/// 应用展示名。
const String kAppLabel = kPureReader ? '漫库阅读器' : '漫库';
