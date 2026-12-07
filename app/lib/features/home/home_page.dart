import 'package:flutter/material.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:provider/provider.dart';

import '../../data/repository.dart';
import '../../config/build_config.dart';
import '../../design/design.dart';
import '../../state/app_state.dart';
import '../../widgets/app_section_header.dart';
import '../../widgets/comic_card.dart';
import '../../widgets/comic_cover.dart';
import '../../widgets/error_view.dart';
import '../../widgets/skeleton_box.dart';
import '../detail/detail_page.dart';
import '../discover/source_unavailable_view.dart';
import '../search/search_page.dart';

/// 首页：品牌栏 + 搜索入口 + 今日推荐 + 分类快捷入口 + 最近更新。
///
/// 数据走 `repository.extras`（站点扩展能力）；拉不到时显示统一错误态，
/// 不影响底部导航与其它 tab。
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.repository,
    this.onSearch,
    this.onCategory,
    this.onOpenComic,
  });

  final ComicRepository repository;

  /// 点击搜索框：默认打开搜索页。
  final VoidCallback? onSearch;

  /// 点击分类快捷入口。
  final ValueChanged<ComicFilter>? onCategory;

  /// 打开作品详情：默认直接 push DetailPage。
  final ValueChanged<ComicSummary>? onOpenComic;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _loading = true;
  String? _error;
  List<ComicSummary> _featured = const [];
  List<ComicSummary> _updates = const [];
  List<HomeSection> _sections = const [];
  bool _featuredFromSections = false;

  /// 当前源既没有 HomeSource 也没有 FilterableSource：显示引导，不显示错误。
  bool _unsupported = false;

  /// 有 FilterableSource 但缺 HomeSource：内容区顶部提示一句。
  bool _noHome = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final home = widget.repository.capability<HomeSource>();
    final filterable = widget.repository.capability<FilterableSource>();
    final supported = home != null || filterable != null;
    setState(() {
      _unsupported = !supported;
      _noHome = home == null;
      _loading = supported &&
          _featured.isEmpty &&
          _updates.isEmpty &&
          _sections.isEmpty;
      _error = null;
    });
    if (!supported) return;

    Object? lastError;
    var sections = const <HomeSection>[];
    if (home != null) {
      try {
        sections = await home.homeSections();
      } catch (error) {
        lastError = error;
      }
    }
    var ranking = const <ComicSummary>[];
    var updates = const <ComicSummary>[];
    if (filterable != null) {
      try {
        ranking = await filterable.ranking();
      } catch (error) {
        lastError = error;
      }
      try {
        updates = await filterable.updates();
      } catch (error) {
        lastError = error;
      }
    }

    if (!mounted) return;
    final hasData = sections.isNotEmpty ||
        ranking.isNotEmpty ||
        updates.isNotEmpty;
    setState(() {
      _sections = sections;
      _updates = updates;
      _featuredFromSections = ranking.isEmpty && sections.isNotEmpty;
      _featured = ranking.isNotEmpty
          ? ranking
          : (sections.isNotEmpty ? sections.first.items : const []);
      _loading = false;
      _error = !hasData && lastError != null
          ? describeError(lastError)
          : null;
    });
    // 已有内容时刷新失败只轻提示，避免内容被错误态顶掉。
    if (hasData && lastError != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('刷新失败：${describeError(lastError)}')),
        );
    }
  }

  void _openSearch() {
    if (widget.onSearch != null) {
      widget.onSearch!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchPage(repository: widget.repository),
      ),
    );
  }

  void _openComic(ComicSummary item) {
    if (widget.onOpenComic != null) {
      widget.onOpenComic!(item);
      return;
    }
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

  void _openCategory(ComicFilter filter) {
    final handler = widget.onCategory;
    if (handler != null) {
      handler(filter);
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('分类浏览即将上线')));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final lineId = app.settings.lineId;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _BrandHeader(onSearch: _openSearch),
              ),
              SliverToBoxAdapter(
                child: _SearchEntry(onTap: _openSearch),
              ),
              if (_unsupported)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 36),
                    child: SourceUnavailableView(
                      title: '当前源不支持首页推荐',
                      message: '当前数据源没有提供首页内容，先搜索想看的漫画吧。',
                      actionLabel: '去搜索',
                      onAction: _openSearch,
                    ),
                  ),
                )
              else if (_loading)
                ..._buildSkeleton(context)
              else if (_error != null &&
                  _featured.isEmpty &&
                  _updates.isEmpty &&
                  _sections.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: ErrorView(
                      title: '首页加载失败',
                      message: _error,
                      onRetry: _load,
                    ),
                  ),
                )
              else ..._buildContent(context, lineId),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSkeleton(BuildContext context) {
    return [
      const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 24, 16, 10),
          child: SkeletonBox(width: 96, height: 18),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: 232,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: 3,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, __) => const SizedBox(
              width: 120,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SkeletonBox(width: 120, height: 168, radius: 12),
                  ),
                  SizedBox(height: 8),
                  SkeletonBox(width: 84, height: 13),
                ],
              ),
            ),
          ),
        ),
      ),
      const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 26, 16, 4),
          child: SkeletonBox(width: 80, height: 17),
        ),
      ),
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (_, __) => const SkeletonComicRow(),
          childCount: 3,
        ),
      ),
    ];
  }

  List<Widget> _buildContent(BuildContext context, int lineId) {
    final slivers = <Widget>[];
    final filterable = widget.repository.capability<FilterableSource>();

    if (_noHome) {
      slivers.add(SliverToBoxAdapter(
        child: _HomeCapabilityBanner(onSearch: _openSearch),
      ));
    }

    if (_featured.isNotEmpty) {
      slivers.add(const SliverToBoxAdapter(
        child: AppSectionHeader(
          title: '今日推荐',
          subtitle: '来自榜单的高人气作品',
        ),
      ));
      slivers.add(SliverToBoxAdapter(
        child: SizedBox(
          height: 236,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: MankuSpacing.md),
            itemCount: _featured.length,
            separatorBuilder: (_, __) => const SizedBox(width: MankuSpacing.sm),
            itemBuilder: (context, index) {
              final item = _featured[index];
              return SizedBox(
                width: 120,
                child: ComicCard(
                  title: item.title,
                  cover: item.cover,
                  repository: widget.repository,
                  lineId: lineId,
                  subtitle: item.latest.isEmpty ? null : item.latest,
                  onTap: () => _openComic(item),
                ),
              );
            },
          ),
        ),
      ));
    }

    if (filterable != null) {
      slivers.add(const SliverToBoxAdapter(
        child: AppSectionHeader(title: '找漫画', subtitle: '按地区与状态快速筛选'),
      ));
      slivers.add(SliverToBoxAdapter(
        child: _CategoryChips(onSelect: _openCategory),
      ));
    }

    // 首页分区：推荐之外的分区继续横滑展示（最多两个，避免页面过长）。
    var shownSections = 0;
    for (var i = 0; i < _sections.length && shownSections < 2; i++) {
      final section = _sections[i];
      if (_featuredFromSections && i == 0) continue;
      if (section.items.isEmpty) continue;
      shownSections++;
      slivers.add(SliverToBoxAdapter(
        child: AppSectionHeader(
          title: section.title,
          subtitle: section.subtitle.isEmpty ? null : section.subtitle,
        ),
      ));
      slivers.add(SliverToBoxAdapter(
        child: SizedBox(
          height: 218,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: MankuSpacing.md),
            itemCount: section.items.length,
            separatorBuilder: (_, __) => const SizedBox(width: MankuSpacing.sm),
            itemBuilder: (context, index) {
              final item = section.items[index];
              return SizedBox(
                width: 112,
                child: ComicCard(
                  title: item.title,
                  cover: item.cover,
                  repository: widget.repository,
                  lineId: lineId,
                  subtitle: item.latest.isEmpty ? null : item.latest,
                  onTap: () => _openComic(item),
                ),
              );
            },
          ),
        ),
      ));
    }

    if (_updates.isNotEmpty) {
      slivers.add(const SliverToBoxAdapter(
        child: AppSectionHeader(title: '最近更新', subtitle: '追更不必等'),
      ));
      slivers.add(
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final item = _updates[index];
              return _UpdateTile(
                item: item,
                repository: widget.repository,
                lineId: lineId,
                onTap: () => _openComic(item),
              );
            },
            childCount: _updates.length > 12 ? 12 : _updates.length,
          ),
        ),
      );
    }

    if (_featured.isEmpty && _updates.isEmpty && _sections.isEmpty) {
      slivers.add(
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 32),
            child: Text(
              '暂时没有推荐内容，下拉刷新试试',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13),
            ),
          ),
        ),
      );
    }

    return slivers;
  }
}

/// 品牌栏：Logo + 标语 + 搜索快捷键。
class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
      child: Row(
        children: [
          const MankuLogo(size: 38, radius: 12, shadow: true),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                kAppLabel,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              Text(
                '每天都有新故事',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const Spacer(),
          IconButton(
            tooltip: '搜索',
            onPressed: onSearch,
            icon: const Icon(Icons.search),
          ),
        ],
      ),
    );
  }
}

/// 搜索入口：看起来像输入框，点击后进入搜索页。
class _SearchEntry extends StatelessWidget {
  const _SearchEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(Icons.search, size: 20, color: scheme.onSurfaceVariant),
                const SizedBox(width: 10),
                Text(
                  '搜索漫画名 / 作者',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 分类快捷 chip。
class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.onSelect});

  final ValueChanged<ComicFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    final chips = <_ChipSpec>[
      const _ChipSpec('日本', Icons.flag_outlined, ComicFilter(category: 1)),
      const _ChipSpec('韩国', Icons.flag_outlined, ComicFilter(category: 2)),
      const _ChipSpec('大陆', Icons.flag_outlined, ComicFilter(category: 3)),
      const _ChipSpec('连载中', Icons.update, ComicFilter(status: 1)),
      const _ChipSpec('已完结', Icons.done_all, ComicFilter(status: 2)),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final chip in chips)
            ActionChip(
              avatar: Icon(chip.icon, size: 16),
              label: Text(chip.label),
              onPressed: () => onSelect(chip.filter),
            ),
        ],
      ),
    );
  }
}

class _ChipSpec {
  const _ChipSpec(this.label, this.icon, this.filter);

  final String label;
  final IconData icon;
  final ComicFilter filter;
}

/// 最近更新列表行。
class _UpdateTile extends StatelessWidget {
  const _UpdateTile({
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MankuSpacing.md,
          vertical: MankuSpacing.xs,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              height: 74,
              child: ComicCover(
                url: item.cover,
                repository: repository,
                lineId: lineId,
                borderRadius: BorderRadius.circular(MankuRadius.sm),
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: MankuSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.latest.isEmpty ? '有新章节更新' : item.latest,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: scheme.outline),
          ],
        ),
      ),
    );
  }
}

/// 缺 HomeSource 但有 FilterableSource 时的轻提示条。
class _HomeCapabilityBanner extends StatelessWidget {
  const _HomeCapabilityBanner({required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
          child: Row(
            children: [
              Icon(Icons.info_outline, size: 17, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '当前源不支持首页推荐，已展示榜单与最近更新',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(onPressed: onSearch, child: const Text('搜索')),
            ],
          ),
        ),
      ),
    );
  }
}
