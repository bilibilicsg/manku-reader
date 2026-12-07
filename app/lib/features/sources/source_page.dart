import 'package:flutter/material.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:provider/provider.dart';

import '../../state/source_state.dart';
import '../../widgets/loading_view.dart';
import 'no_source_view.dart';
import 'source_import_page.dart';

/// 数据源管理：查看已导入的源、切换当前源、启用/停用、删除、导入新源。
///
/// 内置源（漫画库）只能停用，不能删除；用户导入的 JSON 源可删除。
class SourcePage extends StatelessWidget {
  const SourcePage({super.key});

  SourceState? _stateOf(BuildContext context) {
    try {
      return context.watch<SourceState>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  void _openImport(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SourceImportPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _stateOf(context);
    if (state == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('数据源')),
        body: const Center(child: Text('数据源服务未初始化')),
      );
    }
    if (!state.ready) {
      return Scaffold(
        appBar: AppBar(title: const Text('数据源')),
        body: const LoadingView(message: '正在加载数据源…'),
      );
    }

    final sources = state.sources;
    return Scaffold(
      appBar: AppBar(
        title: const Text('数据源'),
        actions: [
          IconButton(
            tooltip: '导入源',
            icon: const Icon(Icons.add_link),
            onPressed: () => _openImport(context),
          ),
        ],
      ),
      body: sources.isEmpty
          ? NoSourceView(onImport: () => _openImport(context))
          : ListView(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
              children: [
                for (final source in sources)
                  _SourceTile(source: source, state: state),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: Text(
                    '当前的源决定搜索、详情和阅读使用哪个站点。'
                    '停用后不会出现在搜索与首页里；删除后已收藏的作品会提示数据源已删除。',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.6,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.source, required this.state});

  final ComicSource source;
  final SourceState state;

  bool get _isBuiltIn => source is! JsonRuleSource;

  bool get _isActive => state.activeId == source.id;

  bool get _isEnabled => state.isEnabled(source.id);

  Future<void> _setActive(BuildContext context) async {
    try {
      await state.setActive(source.id);
      if (!context.mounted) return;
      _toast(context, '已切换到「${source.name}」');
    } catch (error) {
      if (!context.mounted) return;
      _toast(context, '切换失败：$error');
    }
  }

  Future<void> _toggleEnabled(BuildContext context, bool enabled) async {
    try {
      await state.setEnabled(source.id, enabled);
      if (!context.mounted) return;
      _toast(context, enabled ? '已启用「${source.name}」' : '已停用「${source.name}」');
    } catch (error) {
      if (!context.mounted) return;
      _toast(context, '操作失败：$error');
    }
  }

  Future<void> _remove(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除数据源'),
        content: Text(
          '确定删除「${source.name}」吗？删除后，来自这个源的作品会提示数据源已删除。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await state.remove(source.id);
      if (!context.mounted) return;
      _toast(context, '已删除「${source.name}」');
    } catch (error) {
      if (!context.mounted) return;
      _toast(context, '删除失败：$error');
    }
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = _isEnabled;

    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: _isActive
            ? scheme.primaryContainer.withValues(alpha: 0.4)
            : Colors.transparent,
        child: InkWell(
          onTap: enabled ? () => _setActive(context) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _isActive
                        ? scheme.primary
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _isBuiltIn ? Icons.verified_outlined : Icons.extension_outlined,
                    size: 21,
                    color: _isActive ? scheme.onPrimary : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              source.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (_isBuiltIn) ...[
                            const SizedBox(width: 6),
                            _Badge(label: '内置', color: scheme.secondary),
                          ],
                          if (_isActive) ...[
                            const SizedBox(width: 6),
                            _Badge(label: '使用中', color: scheme.primary),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${source.id} · ${source.homeUrl}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: enabled,
                  onChanged: (value) => _toggleEnabled(context, value),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                PopupMenuButton<String>(
                  tooltip: '更多操作',
                  icon: Icon(Icons.more_vert, size: 20, color: scheme.outline),
                  onSelected: (value) {
                    switch (value) {
                      case 'active':
                        _setActive(context);
                      case 'toggle':
                        _toggleEnabled(context, !enabled);
                      case 'remove':
                        _remove(context);
                    }
                  },
                  itemBuilder: (context) => [
                    if (!_isActive)
                      const PopupMenuItem(
                        value: 'active',
                        child: Text('设为当前源'),
                      ),
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(enabled ? '停用' : '启用'),
                    ),
                    if (!_isBuiltIn)
                      const PopupMenuItem(
                        value: 'remove',
                        child: Text('删除'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
