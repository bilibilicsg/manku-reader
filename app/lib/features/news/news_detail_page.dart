import 'package:flutter/material.dart';
import 'package:mhk_source/mhk_source.dart';

import '../../data/repository.dart';
import '../../data/source_provider.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import 'news_image.dart';

/// 资讯详情页：标题 / 日期 / 封面 / 可选中正文段落 / 插图。
class NewsDetailPage extends StatefulWidget {
  const NewsDetailPage({
    super.key,
    required this.repository,
    required this.slug,
    this.title,
  });

  final ComicRepository repository;
  final String slug;

  /// 列表页带过来的标题，用于加载期间的 AppBar 占位。
  final String? title;

  @override
  State<NewsDetailPage> createState() => _NewsDetailPageState();
}

class _NewsDetailPageState extends State<NewsDetailPage> {
  NewsDetail? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final home = widget.repository.capability<HomeSource>();
      if (home == null) throw const NoSourceException('当前源不支持资讯');
      final detail = await home.newsDetail(widget.slug);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = describeError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('资讯')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const LoadingView(message: '正在加载…');
    }
    final error = _error;
    if (error != null) {
      return ErrorView(title: '资讯加载失败', message: error, onRetry: _load);
    }
    final detail = _detail;
    if (detail == null) {
      return const Center(child: Text('资讯不存在'));
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            detail.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          if (detail.date.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.schedule, size: 14, color: scheme.outline),
                const SizedBox(width: 4),
                Text(
                  detail.date,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.outline,
                  ),
                ),
              ],
            ),
          ],
          if (detail.cover.isNotEmpty) ...[
            const SizedBox(height: 16),
            NewsImage(
              url: detail.cover,
              width: double.infinity,
              fit: BoxFit.fitWidth,
              borderRadius: const BorderRadius.all(Radius.circular(12)),
            ),
          ],
          const SizedBox(height: 16),
          for (final paragraph in detail.paragraphs)
            if (paragraph.trim().isNotEmpty) ...[
              SelectableText(
                paragraph.trim(),
                style: theme.textTheme.bodyLarge?.copyWith(
                  height: 1.75,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 14),
            ],
          for (final image in detail.images)
            if (image.trim().isNotEmpty) ...[
              NewsImage(
                url: image.trim(),
                width: double.infinity,
                fit: BoxFit.fitWidth,
                borderRadius: const BorderRadius.all(Radius.circular(12)),
              ),
              const SizedBox(height: 14),
            ],
          if (detail.paragraphs.isEmpty && detail.images.isEmpty)
            Text(
              '暂无正文内容',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
