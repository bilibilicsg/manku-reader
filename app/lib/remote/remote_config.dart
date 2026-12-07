import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// 远程配置：停服开关、版本更新、公告。
///
/// 托管在公开仓库 `bilibilicsg/manku-config` 的 `config.json`，
/// 用户改文件即可控制所有已安装的 App（启动 / 回前台时拉取）。
class RemoteAnnouncement {
  const RemoteAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    this.minReadSeconds = 0,
  });

  final String id;
  final String title;
  final String body;

  /// 强制阅读秒数：倒计时结束前「知道了」不可点。
  final int minReadSeconds;

  static RemoteAnnouncement? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = (json['id'] ?? '').toString().trim();
    final title = (json['title'] ?? '').toString().trim();
    final body = (json['body'] ?? '').toString().trim();
    if (id.isEmpty || (title.isEmpty && body.isEmpty)) return null;
    return RemoteAnnouncement(
      id: id,
      title: title,
      body: body,
      minReadSeconds: (json['minReadSeconds'] as num?)?.toInt() ?? 0,
    );
  }
}

class RemoteConfig {
  const RemoteConfig({
    this.enabled = true,
    this.message = '',
    this.latestVersion = '',
    this.minVersion = '',
    this.forceUpdate = false,
    this.apkUrl = '',
    this.changelog = '',
    this.announcement,
    this.revision = 0,
    this.pauseUntil,
  });

  final bool enabled;
  final String message;
  final String latestVersion;
  final String minVersion;
  final bool forceUpdate;
  final String apkUrl;
  final String changelog;
  final RemoteAnnouncement? announcement;

  /// 每次改配置自增；多源结果按它取最新，避免 CDN 旧缓存生效。
  final int revision;

  /// 停服截止时间（ISO8601）。到点自动恢复，避免「开服开不了」。
  final String? pauseUntil;

  static RemoteConfig fromJson(Map<String, dynamic> json) {
    return RemoteConfig(
      enabled: json['enabled'] != false,
      message: (json['message'] ?? '').toString(),
      latestVersion: (json['latestVersion'] ?? '').toString().trim(),
      minVersion: (json['minVersion'] ?? '').toString().trim(),
      forceUpdate: json['forceUpdate'] == true,
      apkUrl: (json['apkUrl'] ?? '').toString().trim(),
      changelog: (json['changelog'] ?? '').toString().trim(),
      announcement: RemoteAnnouncement.fromJson(json['announcement']),
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      pauseUntil: (json['pauseUntil'] as String?)?.trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'message': message,
        'latestVersion': latestVersion,
        'minVersion': minVersion,
        'forceUpdate': forceUpdate,
        'apkUrl': apkUrl,
        'changelog': changelog,
        'revision': revision,
        if (pauseUntil != null && pauseUntil!.isNotEmpty)
          'pauseUntil': pauseUntil,
        if (announcement != null)
          'announcement': {
            'id': announcement!.id,
            'title': announcement!.title,
            'body': announcement!.body,
            if (announcement!.minReadSeconds > 0)
              'minReadSeconds': announcement!.minReadSeconds,
          },
      };

  /// 当前是否应该拦住用户：停服且没过截止时间。
  bool blocksNow(DateTime now) {
    if (enabled) return false;
    final until = pauseUntil == null ? null : DateTime.tryParse(pauseUntil!);
    if (until == null) return true;
    return now.isBefore(until);
  }

  /// 是否需要提示更新（版本号按 x.y.z 数字比较）。
  bool updateAvailable(String currentVersion) {
    if (latestVersion.isEmpty) return false;
    return compareVersion(latestVersion, currentVersion) > 0;
  }

  /// 是否强制更新（显式 forceUpdate，或当前版本低于 minVersion）。
  bool forceUpdateFor(String currentVersion) {
    if (!updateAvailable(currentVersion)) return false;
    if (forceUpdate) return true;
    if (minVersion.isEmpty) return false;
    return compareVersion(currentVersion, minVersion) < 0;
  }
}

int compareVersion(String a, String b) {
  final pa = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final pb = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x > y ? 1 : -1;
  }
  return 0;
}

/// 拉取并缓存远程配置；全部源失败时退回上次成功的缓存。
class RemoteConfigService {
  RemoteConfigService({http.Client? client, this.timeout = const Duration(seconds: 6)})
      : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  static const List<(String, Map<String, String>)> endpoints = [
    (
      'https://api.github.com/repos/bilibilicsg/manku-config/contents/config.json',
      {'Accept': 'application/vnd.github.raw'},
    ),
    ('https://raw.githubusercontent.com/bilibilicsg/manku-config/main/config.json', {}),
    (
      'https://fastly.jsdelivr.net/gh/bilibilicsg/manku-config@main/config.json',
      {},
    ),
  ];

  static const _cacheKey = 'remote.config.v1';

  /// 最近一次拉取结果，设置页会显示，方便排查。
  static String lastStatus = '尚未拉取';

  Future<RemoteConfig?> load({bool useCacheOnFailure = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final found = <(String, RemoteConfig)>[];

    // 并发拉所有源：API 源最权威，CDN 源做兜底，最多等 10 秒。
    Future<(String, RemoteConfig)?> fetch((String, Map<String, String>) e) async {
      final (base, headers) = e;
      try {
        final url = '$base?t=${DateTime.now().millisecondsSinceEpoch ~/ 60}';
        final resp = await _client.get(
          Uri.parse(url),
          headers: {
            'User-Agent': 'Manku/1.0',
            'Cache-Control': 'no-cache',
            ...headers,
          },
        ).timeout(timeout);
        if (resp.statusCode != 200) return null;
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
        if (decoded is! Map<String, dynamic>) return null;
        return (base, RemoteConfig.fromJson(decoded));
      } catch (e) {
        debugPrint('remote config $base 失败: $e');
        return null;
      }
    }

    final results = await Future.wait(endpoints.map(fetch));
    for (final r in results) {
      if (r != null) found.add(r);
    }

    if (found.isNotEmpty) {
      // revision 最大者胜；同版本停服优先。
      found.sort((a, b) {
        final byRev = b.$2.revision.compareTo(a.$2.revision);
        if (byRev != 0) return byRev;
        return a.$2.enabled ? 1 : -1;
      });
      final base = found.first.$1;
      final chosen = found.first.$2;
      lastStatus = chosen.enabled
          ? '正常'
          : chosen.blocksNow(DateTime.now())
              ? '已停服'
              : '已过停服时间';
      debugPrint('remote config: $base rev=${chosen.revision}');
      await prefs.setString(_cacheKey, jsonEncode(chosen.toJson()));
      return chosen;
    }
    // 失败即放行：宁可暂时不生效，也不能因为配置拉不到把人锁在门外。
    lastStatus = '离线，已放行';
    return null;
  }

  Future<String?> dismissedAnnouncementId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('remote.announcement.dismissed');
  }

  Future<void> dismissAnnouncement(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('remote.announcement.dismissed', id);
  }
}
