import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repository.dart';
import '../../design/design.dart';
import '../../state/app_state.dart';
import '../../widgets/comic_cover.dart';
import '../detail/detail_page.dart';

/// 完整阅读历史：左滑删除单条、可清空，最多展示 AppState.maxHistory 条。
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.repository});

  final ComicRepository repository;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final history = app.recentHistory;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('阅读历史${history.isEmpty ? '' : '（${history.length}）'}'),
        actions: [
          if (history.isNotEmpty)
            TextButton(
              onPressed: () => _confirmClear(context, app),
              child: const Text('清空'),
            ),
        ],
      ),
      body: history.isEmpty
          ? _empty(context)
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: history.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = history[index];
                final subtitle = item.chapterName.isEmpty
                    ? '第 ${item.page} 页'
                    : '${item.chapterName} · 第 ${item.page} 页';
                return Dismissible(
                  key: ValueKey('history_${item.comicId}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: scheme.errorContainer,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: Icon(Icons.delete_outline, color: scheme.onErrorContainer),
                  ),
                  onDismissed: (_) => app.removeHistory(item.comicId),
                  child: ListTile(
                    leading: ComicCover(
                      url: item.cover,
                      repository: repository,
                      width: 48,
                      height: 64,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    title: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(subtitle, maxLines: 1),
                    trailing: Text(
                      _relative(item.updatedAt),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => DetailPage(
                          comicId: item.comicId,
                          repository: repository,
                          title: item.title,
                          cover: item.cover,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _empty(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.history,
              size: 48,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: MankuSpacing.sm),
            const Text('还没有阅读记录'),
            const SizedBox(height: 4),
            Text(
              '读过的漫画会出现在这里，最多保留最近 50 部',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );

  Future<void> _confirmClear(BuildContext context, AppState app) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空阅读历史？'),
        content: const Text('只删除阅读记录，不影响书架收藏。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok == true) app.clearHistory();
  }

  String _relative(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    if (diff.inDays < 30) return '${diff.inDays} 天前';
    return '${time.month}月${time.day}日';
  }
}
