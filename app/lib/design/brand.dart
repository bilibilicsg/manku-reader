import 'package:flutter/material.dart';

/// 漫库品牌色板：直接从 App 图标取样。
///
/// 图标是「灰蓝底 + 米色书页」的柔和对角配色，所以整套 UI 用
/// 低饱和灰蓝做强调色、米白做底色，避免高饱和橙红抢走图标的视觉重心。
abstract final class MankuPalette {
  /// 图标底色（灰蓝）。
  static const Color blue = Color(0xFF788AA0);

  /// 图标书页（米色）。
  static const Color cream = Color(0xFFECD7C4);

  /// 浅色主题：主色比图标蓝略深一点，保证白字可读。
  static const Color primary = Color(0xFF6B7F95);

  /// 暗色主题：提亮后的灰蓝。
  static const Color primaryDark = Color(0xFFA9BCCD);

  /// 浅色底：米白。
  static const Color surface = Color(0xFFFBF8F4);

  /// 暗色底：带蓝调的炭黑。
  static const Color surfaceDark = Color(0xFF14181C);

  /// 品牌渐变（用于「我的」头部等大面积块）。
  static const LinearGradient gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF8397AC), Color(0xFF626F84)],
  );
}

/// 品牌图形：所有「需要放 App 图标」的地方都用它，避免各处用不同的占位 icon。
///
/// 图标本身是圆角方形，这里统一做圆角裁切；[faded] 用于封面占位等需要弱化的场景。
class MankuLogo extends StatelessWidget {
  const MankuLogo({
    super.key,
    this.size = 40,
    this.radius = 10,
    this.faded = false,
    this.shadow = false,
  });

  final double size;
  final double radius;

  /// 占位时半透明显示，避免和真实封面抢注意力。
  final bool faded;

  /// 是否需要投影（出现在渐变头图上时开）。
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    // 图标本身已经是透明圆角方图，不再额外裁剪，避免二次圆角露出毛边。
    final logo = Image.asset(
      'assets/brand/logo_192.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      opacity: faded ? const AlwaysStoppedAnimation(0.35) : null,
    );
    if (!shadow) return logo;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: size * 0.22,
            offset: Offset(0, size * 0.08),
          ),
        ],
      ),
      child: logo,
    );
  }
}
