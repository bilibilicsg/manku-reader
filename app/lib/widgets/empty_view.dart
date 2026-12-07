import 'package:flutter/material.dart';

import '../design/brand.dart';

/// 通用空态：图标 + 标题 + 可选说明和操作按钮。
///
/// [brand] 为 true 时用 App 图标代替 Material 图标（首页/书架这类「项目为空」
/// 的场景），错误类空态仍用具体 icon 更清楚。
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.brand = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  /// 用品牌图标替代 [icon]。
  final bool brand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (brand)
              const MankuLogo(size: 64, radius: 16, faded: true)
            else
              Icon(icon, size: 56, color: scheme.outline),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 18),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
