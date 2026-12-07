import 'package:flutter/material.dart';
import 'package:mhk_source/mhk_source.dart';

import '../../data/repository.dart';
import '../../data/source_provider.dart';
import '../../widgets/empty_view.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import 'news_detail_page.dart';
import 'news_image.dart';

/// 资讯列表页：封面缩略图 + 标题 + 摘要，下拉刷新、滚动加载更多。
///
/// 源站 `/news` 一次返回全量，这里做客户端分页（每次 10 条）。
class NewsListPage extends StatefulWidget {
  const NewsListPage({super.key, required this.repository});

  final ComicRepository repository;

  @override
  State<NewsListPage> createState() => _NewsListPageState();
}

class _NewsListPageState extends State<NewsListPage> {
  static const int _pageSize = 10;

  final ScrollController _scroll = ScrollController();

  List<NewsItem> _items = const [];
  int _visible = _pageSize;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >=
        _scroll.position.maxScrollExtent - 200) {
      _loadMoreLocal();
    }
  }

  Future<void> _load({bool refresh = false}) async {
    if (!refresh) setState(() => _loading = true);
    try {
      final home = widget.repository.capability<HomeSource>();
      if (home == null) throw const NoSourceException('当前源不支持资讯');
      final items = await home.newsList();
      if (!mounted) return;
      setState(() {
        _items = items;
        _visible = items.length < _pageSize ? items.length : _pageSize;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = describeError(error);
      });
    }
  }

  void _loadMoreLocal() {
    if (_visible >= _items.length) return;
    final next = _visible + _pageSize;
    setState(() {
      _visible = next > _items.length ? _items.length : next;
    });
  }

  void _openDetail(NewsItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NewsDetailPage(
          repository: widget.repository,
          slug: item.slug,
          title: item.title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('最新资讯'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: () => _load(refresh: true),
            icon: const Icon(Icons.refresh, size: 20),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(refresh: true),
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const LoadingView(message: '正在加载资讯…');
    }
    final error = _error;
    if (error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 420,
            child: ErrorView(
              title: '资讯加载失败',
              message: error,
              onRetry: _load,
            ),
          ),
        ],
      );
    }
    if (_items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(
            height: 420,
            child: EmptyView(
              icon: Icons.article_outlined,
              title: '暂无资讯',
              message: '稍后再来看看',
            ),
          ),
        ],
      );
    }

    final shown = _items.take(_visible).toList();
    return ListView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: shown.length + 1,
      itemBuilder: (context, index) {
        if (index == shown.length) {
          return _buildFooter();
        }
        final item = shown[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _NewsCard(item: item, onTap: () => _openDetail(item)),
        );
      },
    );
  }

  Widget _buildFooter() {
    final scheme = Theme.of(context).colorScheme;
    final hasMore = _visible < _items.length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: hasMore
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              )
            : Text(
                '没有更多资讯了',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
      ),
    );
  }
}

class _NewsCard extends StatelessWidget {
  const _NewsCard({required this.item, required this.onTap});

  final NewsItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NewsImage(
                url: item.cover,
                width: 104,
                height: 74,
                borderRadius: const BorderRadius.all(Radius.circular(8)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                    if (item.summary.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (item.date.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.date,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.outline,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
