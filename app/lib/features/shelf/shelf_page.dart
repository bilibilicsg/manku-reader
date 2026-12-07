import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repository.dart';
import '../../design/design.dart';
import '../../domain/library_models.dart';
import '../../state/app_state.dart';
import '../../widgets/app_section_header.dart';
import '../../widgets/comic_cover.dart';
import '../../widgets/empty_view.dart';
import '../detail/detail_page.dart';
import '../local/local_library_page.dart';

/// 书架：只展示收藏网格（3:4 封面卡片，长按/角标移出）。
///
/// 「最近阅读」已统一收进「我的」页的阅读历史，这里不再重复展示。
class ShelfPage extends StatelessWidget {
  const ShelfPage({super.key, required this.repository, this.onExplore});

  final ComicRepository repository;

  /// 「去发现」回调；为空时不展示相关按钮（避免点了没反应）。
  final VoidCallback? onExplore;

  void _openDetail(
    BuildContext context, {
    required String comicId,
    required String title,
    String cover = '',
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetailPage(
          comicId: comicId,
          repository: repository,
          title: title,
          cover: cover,
        ),
      ),
    );
  }

  Future<void> _confirmRemove(BuildContext context, ShelfItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('移出书架'),
        content: Text('确定把《${item.title}》移出书架吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('移出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    context.read<AppState>().toggleShelf(
          comicId: item.comicId,
          title: item.title,
          cover: item.cover,
        );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('已移出书架')));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final shelf = app.shelf;
    final lineId = app.settings.lineId;

    final Widget body;
    if (shelf.isEmpty) {
      body = EmptyView(
        icon: Icons.collections_bookmark_outlined,
        brand: true,
        title: '书架空空如也',
        message: '去发现页找几部喜欢的漫画，点「加入书架」就会出现在这里',
        action: onExplore == null
            ? null
            : FilledButton.icon(
                onPressed: onExplore,
                icon: const Icon(Icons.explore, size: 18),
                label: const Text('去发现'),
              ),
      );
    } else {
      body = CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: AppSectionHeader(
              title: '我的收藏',
              subtitle: '共 ${shelf.length} 部',
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 160,
                mainAxisSpacing: 16,
                crossAxisSpacing: 12,
                childAspectRatio: 0.60,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final item = shelf[index];
                  return _ShelfTile(
                    item: item,
                    repository: repository,
                    lineId: lineId,
                    onOpen: () => _openDetail(
                      context,
                      comicId: item.comicId,
                      title: item.title,
                      cover: item.cover,
                    ),
                    onRemove: () => _confirmRemove(context, item),
                  );
                },
                childCount: shelf.length,
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('书架'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const LocalLibraryPage(),
              ),
            ),
            icon: const Icon(Icons.folder_zip_outlined, size: 18),
            label: const Text('本地'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: body,
    );
  }
}

/// 书架单格：3:4 封面 + 双行标题 + 更新时间，右上角可移出。
class _ShelfTile extends StatelessWidget {
  const _ShelfTile({
    required this.item,
    required this.repository,
    required this.lineId,
    required this.onOpen,
    required this.onRemove,
  });

  final ShelfItem item;
  final ComicRepository repository;
  final int lineId;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  String get _meta {
    if (item.latestChapter.isNotEmpty) return item.latestChapter;
    final d = item.updatedAt;
    return '${d.month}月${d.day}日收藏';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      borderRadius: MankuRadius.card,
      onTap: onOpen,
      onLongPress: onRemove,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: MankuRadius.card,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: theme.brightness == Brightness.dark
                              ? 0.35
                              : 0.07,
                        ),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: ComicCover(
                    url: item.cover,
                    repository: repository,
                    lineId: lineId,
                    borderRadius: MankuRadius.card,
                    fit: BoxFit.cover,
                  ),
                ),
                Positioned(
                  top: 5,
                  right: 5,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.42),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onRemove,
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(Icons.close, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
