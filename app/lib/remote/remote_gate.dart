import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/design.dart';
import 'remote_config.dart';

/// 包住主界面：拉远程配置 → 停服页 / 更新弹窗 / 公告弹窗。
class RemoteGate extends StatefulWidget {
  const RemoteGate({super.key, required this.child});

  final Widget child;

  @override
  State<RemoteGate> createState() => _RemoteGateState();
}

class _RemoteGateState extends State<RemoteGate> with WidgetsBindingObserver {
  final RemoteConfigService _service = RemoteConfigService();
  RemoteConfig? _config;
  String _version = '';
  bool _updateShown = false;
  bool _announcementShown = false;
  String? _dismissedId;
  bool _started = false;
  Timer? _retry;
  Timer? _blockedTicker;
  int _retryCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    _retry?.cancel();
    _blockedTicker?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 用户切回 App 时再拉一次，公告/停服不用重启就能生效。
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _init() async {
    final info = await PackageInfo.fromPlatform();
    _version = info.version;
    _dismissedId = await _service.dismissedAnnouncementId();
    await _refresh();
  }

  Future<void> _refresh() async {
    if (_started) {
      // 回前台只做静默刷新，失败保留旧配置；失败时最多再重试 5 次。
      final config = await _service.load();
      if (!mounted) return;
      if (config == null) {
        _scheduleRetry();
        return;
      }
      _retryCount = 0;
      setState(() => _config = config);
      _syncBlockedTicker();
      return;
    }
    _started = true;
    final config = await _service.load();
    if (!mounted) return;
    setState(() => _config = config);
    if (config == null) {
      // 首次没拉到（常见于 GitHub raw 握手超时）：20 秒后自动再试。
      _scheduleRetry();
    } else {
      _retryCount = 0;
      _maybeShowDialogs();
      _syncBlockedTicker();
    }
  }

  /// 停服期间每 30 秒自动重试并刷新页面；到 pauseUntil 或拿到新配置就会自己恢复。
  void _syncBlockedTicker() {
    final blocked = _config?.blocksNow(DateTime.now()) ?? false;
    if (blocked) {
      _blockedTicker ??= Timer.periodic(const Duration(seconds: 30), (_) async {
        if (!mounted) return;
        final config = await _service.load();
        if (!mounted) return;
        setState(() => _config = config ?? _config);
        if (!(_config?.blocksNow(DateTime.now()) ?? false)) {
          _blockedTicker?.cancel();
          _blockedTicker = null;
          _maybeShowDialogs();
        }
      });
    } else {
      _blockedTicker?.cancel();
      _blockedTicker = null;
    }
  }

  void _scheduleRetry() {
    if (_retryCount >= 5) return;
    _retryCount++;
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 20), _refresh);
  }

  void _maybeShowDialogs() {
    final config = _config;
    if (config == null || !config.enabled || !mounted) return;

    if (!_updateShown && config.updateAvailable(_version)) {
      _updateShown = true;
      _showUpdateDialog(config);
      return;
    }
    final a = config.announcement;
    if (!_announcementShown && a != null && a.id != _dismissedId) {
      _announcementShown = true;
      _showAnnouncement(a);
    }
  }

  Future<void> _showUpdateDialog(RemoteConfig config) async {
    final force = config.forceUpdateFor(_version);
    final open = await showDialog<bool>(
      context: context,
      barrierDismissible: !force,
      builder: (ctx) => PopScope(
        canPop: !force,
        child: AlertDialog(
          title: Text('发现新版本 ${config.latestVersion}'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (config.changelog.isNotEmpty) ...[
                  const Text('更新内容：'),
                  const SizedBox(height: 6),
                  Text(config.changelog),
                ] else
                  const Text('建议更新到最新版本，获得更好的阅读体验。'),
                if (force) ...[
                  const SizedBox(height: 12),
                  Text(
                    '当前版本已停止支持，需要更新后才能继续使用。',
                    style: TextStyle(
                      color: Theme.of(ctx).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (!force)
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('稍后'),
              ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('去更新'),
            ),
          ],
        ),
      ),
    );
    if (open == true && config.apkUrl.isNotEmpty) {
      final uri = Uri.tryParse(config.apkUrl);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    }
    // 更新弹窗关掉后，再给公告一个机会。
    if (mounted) _maybeShowAnnouncement();
  }

  void _maybeShowAnnouncement() {
    final a = _config?.announcement;
    if (a == null || _announcementShown || a.id == _dismissedId) return;
    _announcementShown = true;
    _showAnnouncement(a);
  }

  Future<void> _showAnnouncement(RemoteAnnouncement a) async {
    var left = a.minReadSeconds;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          // 每秒减 1，倒计时结束前按钮不可点。
          if (left > 0) {
            Future<void>.delayed(const Duration(seconds: 1), () {
              if (ctx.mounted && left > 0) setLocal(() => left--);
            });
          }
          return AlertDialog(
            title: Text(a.title.isEmpty ? '公告' : a.title),
            content: SingleChildScrollView(child: Text(a.body)),
            actions: [
              FilledButton(
                onPressed: left > 0 ? null : () => Navigator.of(ctx).pop(true),
                child: Text(left > 0 ? '请阅读 ${left}s' : '知道了'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true) {
      await _service.dismissAnnouncement(a.id);
      _dismissedId = a.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    if (config != null && config.blocksNow(DateTime.now())) {
      return _MaintenancePage(
        message: config.message.isEmpty
            ? '服务暂时不可用，请稍后再试。'
            : config.message,
        onRetry: () async {
          final next = await _service.load(useCacheOnFailure: false);
          if (!mounted) return;
          setState(() => _config = next ?? config);
        },
      );
    }
    return widget.child;
  }
}

class _MaintenancePage extends StatelessWidget {
  const _MaintenancePage({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.construction_rounded, size: 56, color: scheme.primary),
              const SizedBox(height: MankuSpacing.md),
              Text('服务暂停中', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: MankuSpacing.sm),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: MankuSpacing.lg),
              OutlinedButton.icon(
                onPressed: () => onRetry(),
                icon: const Icon(Icons.refresh),
                label: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
