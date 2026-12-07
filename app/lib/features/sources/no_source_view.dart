import 'package:flutter/material.dart';

/// 无数据源时的统一空态：说明一句 + 可选「导入源」按钮。
///
/// 只有纯阅读器版（[kPureReader]）允许用户自己导入 JSON 源；漫库完整版内置
/// 漫画库源，传 null 即可隐藏按钮，只显示说明。
class NoSourceView extends StatelessWidget {
  const NoSourceView({
    super.key,
    this.onImport,
    this.title = '还没有数据源',
    this.message = '导入一个 JSON 数据源后，就可以搜索、收藏和阅读了。',
    this.onDark = false,
  });

  /// 点击「导入源」，由调用方负责跳转导入页；为 null 时不显示按钮。
  final VoidCallback? onImport;

  final String title;
  final String message;

  /// 阅读器是黑底，用这套配色。
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final titleColor = onDark ? Colors.white : scheme.onSurface;
    final bodyColor = onDark ? Colors.white70 : scheme.onSurfaceVariant;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.extension_off_outlined,
              size: 64,
              color: onDark ? Colors.white38 : scheme.outline,
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: titleColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: bodyColor,
              ),
            ),
            if (onImport != null) ...[
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: onImport,
                icon: const Icon(Icons.file_upload_outlined, size: 18),
                label: const Text('导入源'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
