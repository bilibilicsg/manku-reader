import 'package:flutter/material.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:provider/provider.dart';

import '../../data/repository.dart';
import '../../domain/library_models.dart';
import '../../remote/remote_config.dart';
import '../../state/app_state.dart';

/// 「我的」页：图源线路选择、清历史、清缓存、版本与关于。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.repository});

  final ComicRepository repository;

  static const String appVersion = '0.8.0';


  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late Future<List<SourceLine>> _linesFuture;

  Future<void> _refreshRemote() async {
    final config = await RemoteConfigService().load(useCacheOnFailure: false);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          config == null
              ? '远程配置拉取失败，请检查网络'
              : '远程配置已刷新：${config.enabled ? '服务正常' : '已停服'}',
        ),
      ),
    );
  }
  List<LineSpeed> _speeds = const [];
  bool _testing = false;

  Future<void> _runSpeedTest() async {
    setState(() => _testing = true);
    try {
      final speeds = await widget.repository.speedTest();
      if (!mounted) return;
      setState(() {
        _speeds = speeds;
        _testing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _testing = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('测速失败，请检查网络')));
    }
  }

  @override
  void initState() {
    super.initState();
    _linesFuture = widget.repository.lines(refresh: true);
  }

  void _reloadLines() {
    setState(() {
      _linesFuture = widget.repository.lines(refresh: true);
    });
  }

  void _selectLine(int lineId, String name) {
    final app = context.read<AppState>();
    app.updateSettings(AppSettings(
      lineId: lineId,
      readingMode: app.settings.readingMode,
    ));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('图源线路已切换为：$name')));
  }

  Future<void> _clearHistory() async {
    final app = context.read<AppState>();
    if (app.history.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('暂无阅读历史')),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空阅读历史'),
        content: Text('将删除 ${app.history.length} 条阅读记录，书架收藏不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    app.clearHistory();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('阅读历史已清空')),
    );
  }

  void _clearImageCache() {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('图片缓存已清理')));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final settings = app.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        children: [
          if (widget.repository.hasLines) ...[
          const _SectionHeader('图源线路'),
          FutureBuilder<List<SourceLine>>(
            future: _linesFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: LinearProgressIndicator(minHeight: 2),
                );
              }
              final lines = snapshot.data ?? const <SourceLine>[];
              if (lines.isEmpty) {
                return ListTile(
                  title: const Text('线路加载失败'),
                  subtitle: const Text('不影响阅读，可稍后重试'),
                  trailing: TextButton(
                    onPressed: _reloadLines,
                    child: const Text('重试'),
                  ),
                );
              }
              return Column(
                children: [
                  _LineTile(
                    title: '自动（测速选最快）',
                    subtitle: '每次打开章节自动测速，选延迟最低的线路',
                    selected: settings.lineId == 0,
                    onTap: () => _selectLine(0, '自动'),
                  ),
                  for (final line in lines)
                    _LineTile(
                      title: line.isDefault ? '${line.name}（默认）' : line.name,
                      subtitle: line.url,
                      selected: settings.lineId == line.id,
                      onTap: () => _selectLine(line.id, line.name),
                    ),
                ],
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.speed),
            title: const Text('线路测速'),
            subtitle: const Text('立即测量 4 条线路，选中延迟最低的一条'),
            trailing: _testing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : TextButton(
                    onPressed: _runSpeedTest,
                    child: const Text('开始'),
                  ),
          ),
          if (_speeds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final speed in _speeds)
                    Chip(
                      avatar: Icon(
                        speed.alive ? Icons.bolt : Icons.error_outline,
                        size: 16,
                        color: speed.alive ? scheme.primary : scheme.error,
                      ),
                      label: Text('${speed.name} ${speed.label}'),
                      backgroundColor: speed.lineId ==
                                  widget.repository.preferredLineId &&
                              speed.alive
                          ? scheme.primaryContainer
                          : null,
                    ),
                ],
              ),
            ),
          ],
          const Divider(),
          const _SectionHeader('阅读'),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('清空阅读历史'),
            subtitle: Text(
              app.history.isEmpty ? '暂无记录' : '共 ${app.history.length} 条记录',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _clearHistory,
          ),
          ListTile(
            leading: const Icon(Icons.cleaning_services_outlined),
            title: const Text('清除图片缓存'),
            subtitle: const Text('清理已下载的封面与章节图片'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _clearImageCache,
          ),
          const Divider(),
          const _SectionHeader('关于'),
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: const Text('远程配置'),
            subtitle: Text(RemoteConfigService.lastStatus),
            trailing: const Icon(Icons.refresh),
            onTap: _refreshRemote,
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('版本'),
            trailing: Text(
              SettingsPage.appVersion,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: scheme.primary,
        ),
      ),
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? scheme.primary : scheme.outline,
      ),
      title: Text(title),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11),
      ),
      trailing: selected
          ? Icon(Icons.check, color: scheme.primary, size: 20)
          : null,
      onTap: onTap,
    );
  }
}
