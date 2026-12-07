import 'package:flutter/material.dart';
import 'package:mhk_source/mhk_source.dart';

import '../../data/repository.dart';
import '../../data/source_provider.dart';
import '../../widgets/comic_cover.dart';
import '../../widgets/empty_view.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../detail/detail_page.dart';

/// 分类页：分类 / 标签 / 连载状态筛选 + 三列封面网格 + 滚动加载更多。
class CategoriesPage extends StatefulWidget {
  const CategoriesPage({
    super.key,
    required this.repository,
    this.initialCategory = 0,
  });

  final ComicRepository repository;

  /// 0 全部 / 1 日本 / 2 韩国 / 3 大陆。
  final int initialCategory;

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  static const List<({int value, String label})> _categories = [
    (value: 0, label: '全部'),
    (value: 1, label: '日本'),
    (value: 2, label: '韩国'),
    (value: 3, label: '大陆'),
  ];

  static const List<({int value, String label})> _statuses = [
    (value: 0, label: '全部'),
    (value: 1, label: '连载中'),
    (value: 2, label: '已完结'),
  ];

  final ScrollController _scroll = ScrollController();

  late int _category = widget.initialCategory;
  int? _tag;
  int _status = 0;

  List<CategoryTag> _tags = const [];
  List<ComicSummary> _items = const [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadTags();
    _loadFirstPage();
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
        _scroll.position.maxScrollExtent - 400) {
      _loadMore();
    }
  }

  Future<void> _loadTags() async {
    try {
      final source = widget.repository.capability<FilterableSource>();
      if (source == null) return;
      final tags = await source.categoryTags();
      if (!mounted) return;
      setState(() => _tags = tags);
    } catch (_) {
      // 标签不是关键路径，失败时不显示标签行。
    }
  }

  ComicFilter _filter({int page = 1}) => ComicFilter(
        category: _category == 0 ? null : _category,
        tag: _tag,
        status: _status == 0 ? null : _status,
        page: page,
      );

  Future<void> _loadFirstPage() async {
    final requestId = ++_requestId;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
      _items = const [];
      _page = 1;
      _hasMore = true;
    });
    try {
      final source = widget.repository.capability<FilterableSource>();
      if (source == null) throw const NoSourceException('当前源不支持分类筛选');
      final result = await source.categories(_filter(page: 1));
      if (!mounted) return;
      if (requestId != _requestId) return;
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
    if (_loading || _loadingMore || !_hasMore) return;
    final requestId = _requestId;
    setState(() => _loadingMore = true);
    try {
      final source = widget.repository.capability<FilterableSource>();
      if (source == null) throw const NoSourceException('当前源不支持分类筛选');
      final result = await source.categories(_filter(page: _page + 1));
      if (!mounted) return;
      if (requestId != _requestId) return;
      final seen = _items.map((e) => e.id).toSet();
      final added = result.where((e) => seen.add(e.id)).toList();
      setState(() {
        _items = [..._items, ...added];
        _page = _page + 1;
        _loadingMore = false;
        _hasMore = added.isNotEmpty;
      });
    } catch (error) {
      if (!mounted) return;
      if (requestId != _requestId) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('加载更多失败：${describeError(error)}')),
        );
    }
  }

  void _selectCategory(int value) {
    if (_category == value) return;
    setState(() => _category = value);
    _loadFirstPage();
  }

  void _selectTag(int? value) {
    if (_tag == value) return;
    setState(() => _tag = value);
    _loadFirstPage();
  }

  void _selectStatus(int value) {
    if (_status == value) return;
    setState(() => _status = value);
    _loadFirstPage();
  }

  bool get _hasFilter =>
      _category != 0 || _tag != null || _status != 0;

  void _clearFilters() {
    setState(() {
      _category = 0;
      _tag = null;
      _status = 0;
    });
    _loadFirstPage();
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('分类'),
        actions: [
          if (_hasFilter)
            TextButton(
              onPressed: _clearFilters,
              child: const Text('清除筛选'),
            ),
        ],
      ),
      body: Column(
        children: [
          _buildFilters(),
          const Divider(height: 1),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ChipRow(
            children: [
              for (final item in _categories)
                ChoiceChip(
                  label: Text(item.label),
                  selected: _category == item.value,
                  visualDensity: VisualDensity.compact,
                  labelPadding:
                      const EdgeInsets.symmetric(horizontal: 4),
                  onSelected: (_) => _selectCategory(item.value),
                ),
            ],
          ),
          const SizedBox(height: 6),
          _ChipRow(
            children: [
              for (final item in _statuses)
                ChoiceChip(
                  label: Text(item.label),
                  selected: _status == item.value,
                  visualDensity: VisualDensity.compact,
                  labelPadding:
                      const EdgeInsets.symmetric(horizontal: 4),
                  onSelected: (_) => _selectStatus(item.value),
                ),
            ],
          ),
          if (_tags.isNotEmpty) ...[
            const SizedBox(height: 6),
            _ChipRow(
              children: [
                ChoiceChip(
                  label: const Text('全部标签'),
                  selected: _tag == null,
                  visualDensity: VisualDensity.compact,
                  labelPadding:
                      const EdgeInsets.symmetric(horizontal: 4),
                  onSelected: (_) => _selectTag(null),
                ),
                for (final tag in _tags)
                  ChoiceChip(
                    label: Text(tag.name),
                    selected: _tag == tag.id,
                    visualDensity: VisualDensity.compact,
                    labelPadding:
                        const EdgeInsets.symmetric(horizontal: 4),
                    onSelected: (_) => _selectTag(tag.id),
                  ),
              ],
            ),
          ],
          if (_loading && !_loadingMore)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(
                minHeight: 2,
                color: scheme.primary,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const LoadingView(message: '正在加载分类…');
    }
    final error = _error;
    if (error != null) {
      return ErrorView(
        title: '分类加载失败',
        message: error,
        onRetry: _loadFirstPage,
      );
    }
    if (_items.isEmpty) {
      return EmptyView(
        icon: Icons.filter_alt_off_outlined,
        title: '没有符合条件的漫画',
        message: '换个分类、标签或状态试试',
        action: _hasFilter
            ? FilledButton.tonal(
                onPressed: _clearFilters,
                child: const Text('清除筛选'),
              )
            : null,
      );
    }
    return RefreshIndicator(
      onRefresh: _loadFirstPage,
      child: GridView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 14,
          crossAxisSpacing: 10,
          childAspectRatio: 0.56,
        ),
        itemCount: _items.length + 1,
        itemBuilder: (context, index) {
          if (index == _items.length) return _buildFooter();
          final item = _items[index];
          return _CategoryTile(
            item: item,
            repository: widget.repository,
            onTap: () => _openDetail(item),
          );
        },
      ),
    );
  }

  Widget _buildFooter() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: _loadingMore
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            )
          : Text(
              _hasMore ? '上滑加载更多' : '没有更多了',
              style:
                  TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
    );
  }
}

class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.item,
    required this.repository,
    required this.onTap,
  });

  final ComicSummary item;
  final ComicRepository repository;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ComicCover(
              url: item.cover,
              repository: repository,
              borderRadius: const BorderRadius.all(Radius.circular(12)),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              height: 1.3,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
