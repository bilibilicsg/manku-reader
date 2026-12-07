import 'package:flutter/material.dart';

import 'brand.dart';
import 'tokens.dart';

/// 漫库品牌主色：取自 App 图标的灰蓝。
const Color mankuBrand = MankuPalette.primary;

/// 暗色下的品牌主色（提亮保证对比度）。
const Color mankuBrandDark = MankuPalette.primaryDark;

/// 构建 Material 3 主题。浅色 / 暗色共用同一套语义与组件样式。
ThemeData buildMankuTheme({Brightness brightness = Brightness.light}) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: mankuBrand,
    brightness: brightness,
  ).copyWith(
    primary: isDark ? mankuBrandDark : mankuBrand,
    onPrimary: isDark ? const Color(0xFF1B2430) : Colors.white,
    primaryContainer:
        isDark ? const Color(0xFF354356) : MankuPalette.cream,
    onPrimaryContainer:
        isDark ? const Color(0xFFDDE6F0) : const Color(0xFF2C3A4A),
    secondary: isDark ? const Color(0xFFD5BEAA) : const Color(0xFF8C7460),
    onSecondary: isDark ? const Color(0xFF2E2318) : Colors.white,
    secondaryContainer:
        isDark ? const Color(0xFF4A3D31) : const Color(0xFFF2E3D5),
    onSecondaryContainer:
        isDark ? const Color(0xFFF0E0D1) : const Color(0xFF3A2D22),
    surface: isDark ? MankuPalette.surfaceDark : MankuPalette.surface,
    surfaceContainerLow:
        isDark ? const Color(0xFF1A2026) : const Color(0xFFFFFFFF),
    surfaceContainerHighest:
        isDark ? const Color(0xFF283038) : const Color(0xFFEDE8E1),
    outlineVariant:
        isDark ? const Color(0xFF3D4752) : const Color(0xFFE0DAD2),
  );

  final base = isDark
      ? Typography.material2021().white
      : Typography.material2021().black;
  final textTheme = base.copyWith(
    headlineSmall:
        base.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2),
    titleLarge:
        base.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.1),
    titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    bodyMedium: base.bodyMedium?.copyWith(height: 1.45),
    bodySmall: base.bodySmall?.copyWith(height: 1.4),
    labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );

  final pill = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(MankuRadius.pill),
  );
  final cardBorder = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(MankuRadius.md),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      titleSpacing: MankuSpacing.md,
      titleTextStyle: textTheme.titleLarge?.copyWith(
        fontSize: 21,
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: pill,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 23,
          color: selected ? scheme.primary : scheme.onSurfaceVariant,
        );
      }),
    ),
    chipTheme: ChipThemeData(
      shape: pill,
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      backgroundColor: scheme.surfaceContainerLow,
      selectedColor: scheme.primaryContainer,
      checkmarkColor: scheme.onPrimaryContainer,
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      secondaryLabelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: scheme.onPrimaryContainer,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      hintStyle: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.8)),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.primary.withValues(alpha: 0.6), width: 1.2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: cardBorder,
        minimumSize: const Size(64, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: cardBorder,
        minimumSize: const Size(64, 44),
        side: BorderSide(color: scheme.outlineVariant),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MankuRadius.sm),
        ),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withValues(alpha: 0.6),
      thickness: 0.6,
      space: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MankuRadius.md),
      ),
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(color: scheme.onInverseSurface, fontSize: 13.5),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      contentPadding: const EdgeInsets.symmetric(horizontal: MankuSpacing.md),
      minLeadingWidth: 20,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearMinHeight: 2.4,
    ),
    iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(MankuRadius.lg)),
      ),
      showDragHandle: true,
    ),
  );
}

/// 浅色主题（App 默认）。
final ThemeData appTheme = buildMankuTheme();

/// 暗色主题。
final ThemeData darkAppTheme = buildMankuTheme(brightness: Brightness.dark);
