import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// 图片磁盘缓存：按 URL 路径落盘，重启 App 后仍可命中（接近浏览器体验）。
/// 插件不可用（如 widget 测试环境）时静默退化为不缓存。
class ImageDiskCache {
  ImageDiskCache({this.maxFiles = 600});

  final int maxFiles;
  Directory? _dir;
  Future<Directory?>? _pending;

  static String keyOf(String url) {
    final i = url.indexOf('/mh/');
    final path = i >= 0 ? url.substring(i + 4) : url;
    return path.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  Future<Directory?> _ensure() {
    final done = _dir;
    if (done != null) return Future.value(done);
    return _pending ??= _init().then((d) {
      _dir = d;
      _pending = null;
      return d;
    });
  }

  Future<Directory?> _init() async {
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/img_cache');
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> read(String url) async {
    final dir = await _ensure();
    if (dir == null) return null;
    final f = File('${dir.path}/${keyOf(url)}');
    try {
      if (!await f.exists()) return null;
      final bytes = await f.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String url, Uint8List bytes) async {
    final dir = await _ensure();
    if (dir == null) return;
    try {
      await File('${dir.path}/${keyOf(url)}').writeAsBytes(bytes, flush: false);
      _prune(dir);
    } catch (_) {
      // 写盘失败不影响阅读。
    }
  }

  void _prune(Directory dir) {
    () async {
      final files = <File>[];
      await for (final e in dir.list()) {
        if (e is File) files.add(e);
      }
      if (files.length <= maxFiles) return;
      files.sort((a, b) => a.statSync().modified.compareTo(b.statSync().modified));
      for (final f in files.take(files.length - maxFiles)) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }();
  }
}
