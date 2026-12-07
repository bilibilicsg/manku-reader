import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/build_config.dart';
import '../../data/repository.dart';
import '../../design/design.dart';
import '../../domain/library_models.dart';
import '../../state/app_state.dart';
import '../../state/auth_state.dart';
import '../../widgets/app_section_header.dart';
import '../../widgets/comic_cover.dart';
import '../detail/detail_page.dart';
import '../sources/source_page.dart';
import 'history_page.dart';
import '../settings/settings_page.dart';

/// 「我的」页：登录态头部 + 真实阅读历史 + 设置 / 关于。
///
/// 阅读历史直接读 [AppState.recentHistory]，点任意一条进入详情页继续阅读；
/// 不再有「即将上线」之类的假入口。
///
/// 登录态来自 [AuthState]（provider 注入）；未注入时按未登录展示，不会崩溃。
/// 登录流程由 auth 模块提供，通过 [onLogin] 回调进入。
class ProfilePage extends StatelessWidget {
  const ProfilePage({
    super.key,
    required this.repository,
    this.auth,
    this.onLogin,
    this.onOpenSettings,
  });

  final ComicRepository repository;

  /// 显式注入的登录态（测试或未接入 Provider 时用）。
  final AuthState? auth;

  /// 点击「登录」；为空时不展示登录按钮（避免死按钮）。
  final VoidCallback? onLogin;

  /// 打开设置页；默认 push [SettingsPage]。
  final VoidCallback? onOpenSettings;

  AuthState? _authOf(BuildContext context) {
    if (auth != null) return auth;
    try {
      return context.watch<AuthState>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (auth != null) {
      return AnimatedBuilder(
        animation: auth!,
        builder: (context, _) => _buildPage(context),
      );
    }
    return _buildPage(context);
  }

  Widget _buildPage(BuildContext context) {
    final app = context.watch<AppState>();
    final loggedInAuth = auth ?? _authOf(context);
    final history = app.recentHistory;
    final lineId = app.settings.lineId;
    final hasLibrary = app.shelf.isNotEmpty || app.history.isNotEmpty;
    final supportsAuth = repository.capability<AuthSource>() != null;

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (supportsAuth)
            SliverToBoxAdapter(
              child: _ProfileHeader(
                auth: loggedInAuth,
                onLogin: onLogin,
                onLogout: () => _handleLogout(context, loggedInAuth),
              ),
            ),
          SliverToBoxAdapter(
            child: AppSectionHeader(
              title: '阅读历史',
              subtitle: history.isEmpty ? null : '共 ${app.history.length} 条',
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
              action: history.length > _historyPreview
                  ? TextButton(
                      onPressed: () => _openHistory(context),
                      child: const Text('查看全部'),
                    )
                  : null,
            ),
          ),
          if (history.isEmpty)
            const SliverToBoxAdapter(child: _EmptyHistory())
          else
            SliverList.builder(
              itemCount: history.length > _historyPreview
                  ? _historyPreview
                  : history.length,
              itemBuilder: (context, index) {
                final item = history[index];
                return _HistoryTile(
                  history: item,
                  repository: repository,
                  lineId: lineId,
                  onTap: () => _openDetail(context, item),
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: MankuSpacing.xs)),
          const SliverToBoxAdapter(
            child: AppSectionHeader(
              title: '设置与关于',
              padding: EdgeInsets.fromLTRB(20, 14, 20, 8),
            ),
          ),
          SliverToBoxAdapter(
            child: Column(
              children: [
                // 只有纯阅读器版需要「数据源」管理（导源/换源/停用）；
                // 漫库完整版内置漫画库源，不暴露任何自定义入口。
                if (kPureReader)
                  _MenuTile(
                    icon: Icons.extension_outlined,
                    title: '数据源',
                    subtitle: repository.source?.name ?? '未导入数据源',
                    onTap: () => _openSources(context),
                  ),
                _MenuTile(
                  icon: Icons.upload_file_outlined,
                  title: '导出书架与历史',
                  subtitle: hasLibrary
                      ? '生成 JSON 备份，通过系统分享保存'
                      : null,
                  enabled: hasLibrary,
                  disabledHint: '暂无收藏和阅读历史可导出',
                  onTap: () => _exportLibrary(context, app),
                ),
                _MenuTile(
                  icon: Icons.file_download_outlined,
                  title: '导入书架与历史',
                  subtitle: '从 JSON 备份恢复，重复项自动合并',
                  onTap: () => _importLibrary(context, app),
                ),
                _MenuTile(
                  icon: Icons.settings_outlined,
                  title: '设置',
                  subtitle: '图源线路、清空历史、清缓存',
                  onTap: () => _openSettings(context),
                ),
              ],
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }

  static const int _historyPreview = 8;

  void _openHistory(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HistoryPage(repository: repository),
      ),
    );
  }

  void _openDetail(BuildContext context, ReadingHistory history) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetailPage(
          comicId: history.comicId,
          repository: repository,
          title: history.title,
          cover: history.cover,
        ),
      ),
    );
  }

  /// 只有 [kPureReader] 版本会出现这个入口。
  void _openSources(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SourcePage()),
    );
  }

  void _openSettings(BuildContext context) {
    if (onOpenSettings != null) {
      onOpenSettings!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(repository: repository),
      ),
    );
  }

  Future<void> _exportLibrary(BuildContext context, AppState app) async {
    final String json;
    try {
      json = app.exportLibraryJson();
    } catch (_) {
      _toast(context, '导出失败，请稍后重试');
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final stamp = _dateStamp(DateTime.now());
      final file = File('${dir.path}/manku-library-$stamp.json');
      await file.writeAsString(json, flush: true);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/json')],
        subject: '漫库备份（$stamp）',
        text: '漫库书架与阅读历史备份（$stamp）',
      );
    } catch (_) {
      if (!context.mounted) return;
      _toast(context, '导出失败，请检查存储权限后重试');
    }
  }

  Future<void> _importLibrary(BuildContext context, AppState app) async {
    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: true,
      );
    } catch (_) {
      if (!context.mounted) return;
      _toast(context, '无法打开文件选择器');
      return;
    }
    if (picked == null || picked.files.isEmpty) return;

    final String text;
    try {
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes != null) {
        text = utf8.decode(bytes);
      } else if (file.path != null) {
        text = await File(file.path!).readAsString();
      } else {
        throw const FormatException('无法读取文件内容');
      }
    } catch (_) {
      if (!context.mounted) return;
      _toast(context, '文件读取失败，请重试');
      return;
    }

    if (!context.mounted) return;
    try {
      final summary = app.importLibraryJson(text);
      _toast(context, '导入完成：${summary.message}');
    } on FormatException catch (error) {
      _toast(context, '文件格式不正确：${error.message}');
    } catch (_) {
      _toast(context, '导入失败，请确认文件来自漫库备份');
    }
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleLogout(BuildContext context, AuthState? auth) async {
    if (auth == null) return;
    await auth.logout();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('已退出登录')));
  }

}

/// 顶部登录卡片：已登录显示昵称/邮箱与退出；未登录显示引导。
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.auth,
    required this.onLogin,
    required this.onLogout,
  });

  final AuthState? auth;
  final VoidCallback? onLogin;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final loggedIn = auth?.isLoggedIn ?? false;
    final nickname = auth?.nickname?.trim() ?? '';
    final email = auth?.email?.trim() ?? '';
    final initial = nickname.isNotEmpty
        ? nickname.substring(0, 1)
        : (email.isNotEmpty ? email.substring(0, 1) : '漫');

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MankuRadius.lg),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primary, scheme.primary.withValues(alpha: 0.72)],
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 27,
            backgroundColor: Colors.white.withValues(alpha: 0.22),
            child: loggedIn
                ? Text(
                    initial.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  )
                : const MankuLogo(size: 34, radius: 9),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  loggedIn ? (nickname.isNotEmpty ? nickname : '漫库用户') : '未登录',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  loggedIn
                      ? (email.isNotEmpty ? email : '书架与历史已保存在本机')
                      : (onLogin == null
                          ? '书架与阅读记录保存在本机'
                          : '登录后同步书架与阅读记录'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.white.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (loggedIn)
            TextButton(
              onPressed: onLogout,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.18),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: const Text('退出登录'),
            )
          else if (onLogin != null)
            FilledButton(
              onPressed: onLogin,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: scheme.primary,
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              child: const Text('登录'),
            ),
        ],
      ),
    );
  }
}

/// 阅读历史一行：封面 + 书名 + 进度 + 最近时间，点击进详情继续阅读。
class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.history,
    required this.repository,
    required this.lineId,
    required this.onTap,
  });

  final ReadingHistory history;
  final ComicRepository repository;
  final int lineId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final progress = history.chapterName.isEmpty
        ? '第 ${history.page} 页'
        : '${history.chapterName} · 第 ${history.page} 页';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: MankuRadius.card,
        child: InkWell(
          onTap: onTap,
          borderRadius: MankuRadius.card,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 48,
                  height: 64,
                  child: ComicCover(
                    url: history.cover,
                    repository: repository,
                    lineId: lineId,
                    borderRadius: BorderRadius.circular(MankuRadius.sm),
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        history.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              progress,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _relativeTime(history.updatedAt),
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right, size: 20, color: scheme.outline),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 历史为空时的占位（不是按钮，不会点了没反应）。
class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: MankuRadius.card,
      ),
      child: Row(
        children: [
          const MankuLogo(size: 26, radius: 7, faded: true),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '还没有阅读记录，去首页挑一部漫画，进度会自动保存在这里',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _dateStamp(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}${two(date.month)}${two(date.day)}';
}

String _relativeTime(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays < 7) return '${diff.inDays} 天前';
  return '${time.month}月${time.day}日';
}

/// 列表入口行；[enabled] 为 false 时置灰并显示 [disabledHint]。
class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.enabled = true,
    this.disabledHint,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool enabled;
  final String? disabledHint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final disabled = !enabled;
    final hint = disabled ? (disabledHint ?? subtitle) : subtitle;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: MankuSpacing.sm,
        vertical: 2,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(MankuRadius.md),
        child: InkWell(
          onTap: disabled ? null : onTap,
          borderRadius: BorderRadius.circular(MankuRadius.md),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: disabled
                        ? scheme.surfaceContainerHighest
                        : scheme.primaryContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(MankuRadius.sm),
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: disabled ? scheme.outline : scheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: disabled ? scheme.outline : scheme.onSurface,
                        ),
                      ),
                      if (hint != null && hint.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          hint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: disabled
                                ? scheme.outline
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                disabled || onTap == null
                    ? const SizedBox.shrink()
                    : Icon(
                        Icons.chevron_right,
                        size: 20,
                        color: scheme.outline,
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

