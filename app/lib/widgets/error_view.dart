import 'package:flutter/material.dart';
import '../data/source_provider.dart';

/// 把异常转成适合展示给用户的一句话。
String describeError(Object error) {
  if (error is NoSourceException) return error.message;
  final raw = error.toString();
  if (raw.contains('SocketException') ||
      raw.contains('Failed host lookup') ||
      raw.contains('Connection refused') ||
      raw.contains('Connection closed')) {
    return '网络连接失败，请检查网络后重试';
  }
  if (raw.contains('TimeoutException') || raw.contains('timed out')) {
    return '请求超时，请稍后重试';
  }
  if (raw.startsWith('ManhuakuException(')) {
    var inner = raw.substring('ManhuakuException('.length);
    if (inner.endsWith(')')) inner = inner.substring(0, inner.length - 1);
    return inner.isEmpty ? '数据源返回异常' : inner;
  }
  if (raw.startsWith('Exception: ')) {
    return raw.substring('Exception: '.length);
  }
  return raw;
}

/// 通用错误态：图标 + 标题 + 可选说明、重试按钮与附加操作。
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.title,
    this.message,
    this.onRetry,
    this.color,
    this.extra,
  });

  final String title;
  final String? message;
  final VoidCallback? onRetry;

  /// 文字/图标主色，深色阅读器里传白色。
  final Color? color;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final titleColor = color ?? scheme.onSurface;
    final messageColor = color == null
        ? scheme.onSurfaceVariant
        : color!.withValues(alpha: 0.75);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 52,
              color: color == null ? scheme.outline : color!.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: titleColor,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: messageColor,
                  height: 1.4,
                ),
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('重试'),
              ),
            ],
            if (extra != null) ...[
              const SizedBox(height: 10),
              extra!,
            ],
          ],
        ),
      ),
    );
  }
}
