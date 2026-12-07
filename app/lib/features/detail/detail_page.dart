import 'package:flutter/material.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:provider/provider.dart';

import '../../config/build_config.dart';
import '../../data/repository.dart';
import '../../domain/library_models.dart';
import '../../state/app_state.dart';
import '../../widgets/comic_cover.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../reader/reader_page.dart';
import '../sources/no_source_view.dart';
import '../sources/source_import_page.dart';

/// 作品详情：封面 / 元信息 / 简介 / 收藏 / 章节列表（可切换正倒序）。
class DetailPage extends StatefulWidget {
  const DetailPage({
    super.key,
    required this.comicId,
    required this.repository,
    this.title,
    this.cover,
  });

  final String comicId;
  final ComicRepository repository;

  /// 从搜索结果/书架带过来的已知信息，加载完成前先展示。
  final String? title;
  final String? cover;

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  ComicDetail? _detail;
  bool _loading = true;
  String? _error;

  /// true = 倒序（默认，最新章节在前）。
  bool _descending = true;
  bool _descriptionExpanded = false;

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
      final detail = await widget.repository.comic(widget.comicId);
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

  void _openReader(int chapterIndex, {int page = 1}) {
    final detail = _detail;
    if (detail == null || detail.chapters.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReaderPage(
          comicId: detail.id,
          comicTitle: detail.title,
          cover: detail.cover,
          chapters: detail.chapters,
          initialChapterIndex: chapterIndex,
          initialPage: page,
          repository: widget.repository,
        ),
      ),
    );
  }

  void _continueReading() {
    final detail = _detail;
    if (detail == null || detail.chapters.isEmpty) return;
    final history = context.read<AppState>().historyFor(detail.id);
    if (history == null) {
      _openReader(0);
      return;
    }
    final index =
        detail.chapters.indexWhere((chapter) => chapter.id == history.chapterId);
    _openReader(index < 0 ? 0 : index, page: history.page);
  }

  void _toggleShelf(ComicDetail detail, bool onShelf) {
    context.read<AppState>().toggleShelf(
          comicId: detail.id,
          title: detail.title,
          cover: detail.cover,
          latestChapter:
              detail.chapters.isEmpty ? '' : detail.chapters.last.name,
        );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(onShelf ? '已从书架移除' : '已加入书架')),
    );
  }

  /// 纯阅读器版才允许导入源；漫库完整版内置漫画库源，不暴露自定义入口。
  void _openSourceImport() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SourceImportPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final app = context.watch<AppState>();
    final detail = _detail;
    final onShelf = app.isOnShelf(widget.comicId);
    final history = app.historyFor(widget.comicId);

    Widget body;
    if (_loading) {
      body = const LoadingView(message: '正在加载详情…');
    } else if (!widget.repository.hasSource) {
      body = NoSourceView(
        onImport: kPureReader ? _openSourceImport : null,
        title: kPureReader ? '还没有数据源' : '数据源不可用',
        message: kPureReader
            ? '导入一个 JSON 数据源后，就可以搜索、收藏和阅读了。'
            : '请检查网络后重试，或稍后再打开。',
      );
    } else if (_error != null) {
      body = ErrorView(
        title: '详情加载失败',
        message: _error,
        onRetry: _load,
      );
    } else if (detail == null) {
      body = const ErrorView(title: '没有找到这部作品');
    } else {
      body = _buildContent(
        detail,
        scheme,
        onShelf,
        history,
        app.settings.lineId,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          detail?.title ?? widget.title ?? '详情',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: body,
    );
  }

  Widget _buildContent(
    ComicDetail detail,
    ColorScheme scheme,
    bool onShelf,
    ReadingHistory? history,
    int lineId,
  ) {
    final chapters = detail.chapters;
    final order = List<int>.generate(chapters.length, (index) => index);
    final ordered = _descending ? order.reversed.toList() : order;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _Header(
            detail: detail,
            fallbackTitle: widget.title,
            fallbackCover: widget.cover,
            lineId: lineId,
            repository: widget.repository,
            onShelf: onShelf,
            onToggleShelf: () => _toggleShelf(detail, onShelf),
            onContinue: chapters.isEmpty ? null : _continueReading,
            continueLabel: history == null ? '开始阅读' : '继续阅读',
            progress: history,
          ),
        ),
        SliverToBoxAdapter(
          child: _Description(
            text: detail.description,
            expanded: _descriptionExpanded,
            onToggle: () =>
                setState(() => _descriptionExpanded = !_descriptionExpanded),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
            child: Row(
              children: [
                Text(
                  '章节',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 6),
                Text(
                  '${chapters.length}',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: chapters.length < 2
                      ? null
                      : () => setState(() => _descending = !_descending),
                  icon: Icon(
                    _descending ? Icons.arrow_downward : Icons.arrow_upward,
                    size: 16,
                  ),
                  label: Text(_descending ? '倒序' : '正序'),
                ),
              ],
            ),
          ),
        ),
        if (chapters.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('暂无章节')),
            ),
          )
        else
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, position) {
                final chapter = chapters[ordered[position]];
                final isCurrent =
                    history != null && history.chapterId == chapter.id;
                return ListTile(
                  dense: true,
                  selected: isCurrent,
                  selectedTileColor:
                      scheme.primaryContainer.withValues(alpha: 0.35),
                  leading: Icon(
                    isCurrent
                        ? Icons.play_circle_fill
                        : Icons.play_circle_outline,
                    color: isCurrent ? scheme.primary : scheme.outline,
                  ),
                  title: Text(
                    chapter.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight:
                          isCurrent ? FontWeight.w600 : FontWeight.w400,
                      color: isCurrent ? scheme.primary : null,
                    ),
                  ),
                  trailing: isCurrent
                      ? Text(
                          '上次读到第 ${history!.page} 页',
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.primary,
                          ),
                        )
                      : null,
                  onTap: () => _openReader(
                    ordered[position],
                    page: isCurrent ? history!.page : 1,
                  ),
                );
              },
              childCount: ordered.length,
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.detail,
    required this.fallbackTitle,
    required this.fallbackCover,
    required this.lineId,
    required this.repository,
    required this.onShelf,
    required this.onToggleShelf,
    required this.onContinue,
    required this.continueLabel,
    this.progress,
  });

  final ComicDetail detail;
  final String? fallbackTitle;
  final String? fallbackCover;
  final int lineId;
  final ComicRepository repository;
  final bool onShelf;
  final VoidCallback onToggleShelf;
  final VoidCallback? onContinue;
  final String continueLabel;
  final ReadingHistory? progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cover = detail.cover.isNotEmpty ? detail.cover : (fallbackCover ?? '');
    final tags = <String>[
      if (detail.status.isNotEmpty) detail.status,
      if (detail.type.isNotEmpty) detail.type,
    ];
    final h = progress;
    final historyText =
        h == null ? null : '上次读到：${h.chapterName} · 第 ${h.page} 页';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: AspectRatio(
              aspectRatio: 3 / 4,
              child: ComicCover(
                url: cover,
                repository: repository,
                lineId: lineId,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  detail.title.isEmpty
                      ? (fallbackTitle ?? '')
                      : detail.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in tags)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            tag,
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (detail.author.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '作者：${detail.author}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
                if (detail.updated.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    '更新：${detail.updated}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (historyText != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    historyText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: scheme.primary),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (onContinue != null)
                      FilledButton.icon(
                        onPressed: onContinue,
                        icon: const Icon(Icons.play_arrow, size: 18),
                        label: Text(continueLabel),
                      ),
                    OutlinedButton.icon(
                      onPressed: onToggleShelf,
                      icon: Icon(
                        onShelf ? Icons.check : Icons.add,
                        size: 18,
                      ),
                      label: Text(onShelf ? '已在书架' : '加入书架'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Description extends StatelessWidget {
  const _Description({
    required this.text,
    required this.expanded,
    required this.onToggle,
  });

  final String text;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final canExpand = text.length > 80;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '简介',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            text,
            maxLines: expanded ? null : 3,
            overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (canExpand)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onToggle,
                child: Text(expanded ? '收起' : '展开'),
              ),
            ),
        ],
      ),
    );
  }
}
