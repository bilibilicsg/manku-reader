import 'package:flutter/material.dart';

/// 资讯配图：站点图片需要移动浏览器 UA + Referer，直接 Image.network 会 403。
class NewsImage extends StatelessWidget {
  const NewsImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;

  static const Map<String, String> headers = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    'Referer': 'https://www.manhuaku.com.cn/',
  };

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: url.isEmpty
          ? _placeholder(context)
          : Image.network(
              url,
              width: width,
              height: height,
              fit: fit,
              headers: headers,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return _placeholder(context, loading: true);
              },
              errorBuilder: (context, error, stackTrace) =>
                  _placeholder(context, broken: true),
            ),
    );
  }

  Widget _placeholder(
    BuildContext context, {
    bool broken = false,
    bool loading = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: loading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              broken ? Icons.broken_image_outlined : Icons.image_outlined,
              size: 24,
              color: scheme.outline,
            ),
    );
  }
}
