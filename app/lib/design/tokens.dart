import 'package:flutter/widgets.dart';

/// 漫库设计令牌：全局统一的间距、圆角与动效时长。
///
/// 页面里不要再手写魔法数字，统一从这里取值，保证视觉节奏一致。
abstract final class MankuSpacing {
  /// 4
  static const double xxs = 4;

  /// 8
  static const double xs = 8;

  /// 12
  static const double sm = 12;

  /// 16（页面主边距）
  static const double md = 16;

  /// 24
  static const double lg = 24;

  /// 32
  static const double xl = 32;

  /// 页面左右边距。
  static const EdgeInsets page = EdgeInsets.symmetric(horizontal: md);
}

/// 圆角：卡片 12、大卡片/弹层 16、胶囊 999。
abstract final class MankuRadius {
  static const double sm = 10;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;

  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius card = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));
}

/// 动效时长。
abstract final class MankuDuration {
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 360);
}
