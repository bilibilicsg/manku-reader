import 'package:flutter/material.dart';

/// 通用加载态：转圈 + 可选文案。
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message, this.color});

  /// 转圈和文案的颜色（阅读器等深色背景场景传白色）。
  final Color? color;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textColor = color ?? scheme.onSurfaceVariant;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 30,
            height: 30,
            child: CircularProgressIndicator(
              strokeWidth: 2.6,
              color: color ?? scheme.primary,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 12),
            Text(
              message!,
              style: TextStyle(fontSize: 13, color: textColor),
            ),
          ],
        ],
      ),
    );
  }
}
