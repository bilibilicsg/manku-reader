import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../design/brand.dart';

const String _ua =
    'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/131 Mobile Safari/537.36';

const Map<String, String> _imageHeaders = {
  'User-Agent': _ua,
  'Referer': 'https://www.manhuaku.com.cn/',
};

/// 网络封面/图片。
///
/// 传入的 [url] 可能是源站原始地址；若给了 [repository]，会先用
/// `resolveImageUrl` 换成当前图源线路。渲染失败时（比如线路图片 404）
/// 自动回退到原始地址，再失败才显示占位图。
class ComicCover extends StatefulWidget {
  const ComicCover({
    super.key,
    this.url = '',
    this.repository,
    this.lineId = 0,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
    this.placeholderIcon,
  });

  final String url;
  final ComicRepository? repository;
  final int lineId;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;
  final IconData? placeholderIcon;

  @override
  State<ComicCover> createState() => _ComicCoverState();
}

/// 封面占位：默认用品牌图标（弱化显示），调用方指定 icon 时仍用 icon。
class _PlaceholderBrand extends StatelessWidget {
  const _PlaceholderBrand({this.icon});

  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (icon != null) {
      return Icon(icon, size: 28, color: scheme.outline);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.biggest.shortestSide;
        final double size =
            side.isFinite ? side.clamp(20.0, 44.0).toDouble() * 0.8 : 28.0;
        return MankuLogo(size: size, radius: size * 0.24, faded: true);
      },
    );
  }
}

class _ComicCoverState extends State<ComicCover> {
  String? _resolved;
  bool _useRaw = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant ComicCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.lineId != widget.lineId ||
        oldWidget.repository != widget.repository) {
      _useRaw = false;
      _resolved = null;
      _resolve();
    }
  }

  Future<void> _resolve() async {
    final repo = widget.repository;
    final raw = widget.url;
    if (raw.isEmpty || repo == null) return;
    try {
      final resolved = await repo.resolveImageUrl(raw, lineId: widget.lineId);
      if (!mounted) return;
      setState(() => _resolved = resolved);
    } catch (_) {
      // 解析失败就直接用原始地址。
    }
  }

  bool get _hasRaw => widget.url.startsWith('http');

  String? get _effectiveUrl {
    if (_useRaw) return _hasRaw ? widget.url : null;
    if (_resolved != null && _resolved!.isNotEmpty) return _resolved;
    if (widget.repository == null && _hasRaw) return widget.url;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final url = _effectiveUrl;
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: url == null
          ? _placeholder(context)
          : CachedNetworkImage(
              imageUrl: url,
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
              httpHeaders: _imageHeaders,
              fadeInDuration: const Duration(milliseconds: 150),
              placeholder: (context, _) => _placeholder(context),
              errorWidget: (context, failedUrl, error) {
                _scheduleRawFallback(failedUrl);
                return _placeholder(context, broken: true);
              },
            ),
    );
  }

  /// 线路图片失败时回退到原始地址（仅一次）。
  void _scheduleRawFallback(String failedUrl) {
    if (_useRaw || !_hasRaw || failedUrl == widget.url) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _useRaw = true);
    });
  }

  Widget _placeholder(BuildContext context, {bool broken = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: widget.width,
      height: widget.height,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: broken
          ? Icon(Icons.broken_image_outlined, size: 28, color: scheme.outline)
          : _PlaceholderBrand(icon: widget.placeholderIcon),
    );
  }
}
