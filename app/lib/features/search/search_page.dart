import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:provider/provider.dart';

import '../../config/build_config.dart';
import '../../data/repository.dart';
import '../../state/app_state.dart';
import '../../widgets/comic_cover.dart';
import '../../widgets/empty_view.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../detail/detail_page.dart';
import '../sources/no_source_view.dart';
import '../sources/source_import_page.dart';

/// 发现页：防抖搜索 + 上滑加载更多 + 网格结果。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.repository});

  final ComicRepository repository;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const Duration _debounceDuration = Duration(milliseconds: 450);

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();

  Timer? _debounce;
  String _query = '';
  List<ComicSummary> _items = [];
  int _page = 1;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      _loadMore();
    }
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    // 立刻刷新一次，让清空按钮跟随输入框状态。
    setState(() {});
    final keyword = value.trim();
    _debounce = Timer(_debounceDuration, () => _search(keyword));
  }

  void _submit(String value) {
    _debounce?.cancel();
    _search(value.trim());
  }

  void _clearQuery() {
    _debounce?.cancel();
    _controller.clear();
    _search('');
  }

  Future<void> _search(String keyword) async {
    if (!widget.repository.hasSource) return;
    final requestId = ++_requestId;
    setState(() {
      _query = keyword;
      _items = [];
      _page = 1;
      _hasMore = true;
      _loadingMore = false;
      _error = null;
      _loading = keyword.isNotEmpty;
    });
    if (keyword.isEmpty) return;
    try {
      final result = await widget.repository.search(keyword, page: 1);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _items = result;
        _loading = false;
        _hasMore = result.isNotEmpty;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loading = false;
        _error = describeError(error);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _query.isEmpty) return;
    final requestId = _requestId;
    setState(() => _loadingMore = true);
    try {
      final result = await widget.repository.search(_query, page: _page + 1);
      if (!mounted || requestId != _requestId) return;
      final seen = _items.map((e) => e.id).toSet();
      final added = result.where((e) => seen.add(e.id)).toList();
      setState(() {
        _items = [..._items, ...added];
        _page = _page + 1;
        _loadingMore = false;
        _hasMore = added.isNotEmpty;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('加载更多失败：${describeError(error)}')),
        );
    }
  }

  Future<void> _openImport() async {
    if (!kPureReader) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SourceImportPage()),
    );
    if (mounted) setState(() {});
  }

  void _openDetail(ComicSummary item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetailPage(
          comicId: item.id,
          repository: widget.repository,
          title: item.title,
          cover: item.cover,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.repository.hasSource) {
      return Scaffold(
        appBar: AppBar(title: const Text('搜索')),
        body: NoSourceView(
          onImport: kPureReader ? _openImport : null,
          title: kPureReader ? '还没有数据源' : '数据源不可用',
          message: kPureReader
              ? '导入一个 JSON 数据源后，就可以搜索、收藏和阅读了。'
              : '请检查网络后重试，或稍后再搜索。',
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final lineId = context.watch<AppState>().settings.lineId;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: _buildSearchField(scheme),
      ),
      body: _buildBody(scheme, lineId),
    );
  }

  Widget _buildSearchField(ColorScheme scheme) {
    return TextField(
      controller: _controller,
      textInputAction: TextInputAction.search,
      onChanged: _onChanged,
      onSubmitted: _submit,
      decoration: InputDecoration(
        hintText: '搜索漫画名 / 作者',
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: _controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: '清空',
                icon: const Icon(Icons.close, size: 18),
                onPressed: _clearQuery,
              ),
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _buildBody(ColorScheme scheme, int lineId) {
    if (_loading) {
      return const LoadingView(message: '正在搜索…');
    }
    final error = _error;
    if (error != null) {
      return ErrorView(
        title: '搜索失败',
        message: error,
        onRetry: () => _search(_query),
      );
    }
    if (_query.isEmpty) {
      return const EmptyView(
        icon: Icons.travel_explore,
        title: '发现漫画',
        message: '输入漫画名或作者，开始找书',
      );
    }
    if (_items.isEmpty) {
      return EmptyView(
        icon: Icons.search_off,
        title: '没有找到「$_query」',
        message: '换个关键词再试试',
      );
    }
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 150,
              mainAxisSpacing: 14,
              crossAxisSpacing: 12,
              childAspectRatio: 0.58,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final item = _items[index];
                return _SearchResultTile(
                  item: item,
                  repository: widget.repository,
                  lineId: lineId,
                  onTap: () => _openDetail(item),
                );
              },
              childCount: _items.length,
            ),
          ),
        ),
        SliverToBoxAdapter(child: _buildFooter(scheme)),
      ],
    );
  }

  Widget _buildFooter(ColorScheme scheme) {
    Widget child;
    if (_loadingMore) {
      child = const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.2),
      );
    } else if (_hasMore) {
      child = Text(
        '上滑加载更多',
        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
      );
    } else {
      child = Text(
        '没有更多结果了',
        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(child: child),
    );
  }
}

/// 搜索结果单格：封面 + 标题 + 最新章节。
class _SearchResultTile extends StatelessWidget {
  const _SearchResultTile({
    required this.item,
    required this.repository,
    required this.lineId,
    required this.onTap,
  });

  final ComicSummary item;
  final ComicRepository repository;
  final int lineId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ComicCover(
              url: item.cover,
              repository: repository,
              lineId: lineId,
              fit: BoxFit.cover,
              borderRadius: const BorderRadius.all(Radius.circular(8)),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          if (item.latest.isNotEmpty)
            Text(
              item.latest,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
