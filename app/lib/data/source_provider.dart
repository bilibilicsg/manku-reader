/// 数据源提供者：仓库从它取「当前激活的数据源」。
library;

import 'package:mhk_source/mhk_source.dart';

/// 由一个实现（通常是 `SourceState`）提供当前源；仓库层只依赖这个接口，
/// 便于测试时注入假源。
abstract interface class SourceProvider {
  /// 当前激活的源；没有可用源时返回 null。
  ComicSource? get activeSource;

  /// 当前激活源是否支持图片线路（镜像 CDN）。
  bool get supportsLines;

  /// 下载图片时附加的请求头（UA / Referer），由源决定。
  Map<String, String> get imageHeaders;
}

/// 没有可用数据源时抛出，UI 据此显示「导入源」空态。
class NoSourceException implements Exception {
  const NoSourceException([this.message = '还没有导入数据源']);

  final String message;

  @override
  String toString() => message;
}
