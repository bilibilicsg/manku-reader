/// 本地漫画库：负责文件系统与索引。
///
/// 目录结构（在 app documents 目录下）：
///   local_comics/
///     library.json          —— 索引（[LocalLibrary] 的 JSON）
///     <comicId>/
///       ch01/0001.jpg ...   —— 每章一个子目录，页名 4 位补零保证顺序
///       ch02/...
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/local_models.dart';

class LocalStore {
  LocalStore._(this.baseDir);

  /// 本地漫画库根目录（绝对路径）。
  final Directory baseDir;

  static Future<LocalStore> open() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'local_comics'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return LocalStore._(dir);
  }

  File get _indexFile => File(p.join(baseDir.path, 'library.json'));

  /// 把相对路径拼成绝对路径。
  String abs(String rel) => p.join(baseDir.path, rel);

  // ---- 索引读写 ----

  Future<List<LocalComic>> loadLibrary() async {
    try {
      if (!await _indexFile.exists()) return [];
      final raw = await _indexFile.readAsString();
      final lib = LocalLibrary.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return lib.comics;
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveLibrary(List<LocalComic> comics) async {
    final lib = LocalLibrary(comics: comics);
    await _indexFile.writeAsString(jsonEncode(lib.toJson()));
  }

  Future<void> _appendToLibrary(LocalComic comic) async {
    final comics = await loadLibrary();
    comics.add(comic);
    await _saveLibrary(comics);
  }

  // ---- 导入 ----

  /// 导入一个 zip / cbz：子目录 = 章节，顶层图片 = 单章或「其他」。
  ///
  /// 用 [InputFileStream] 流式解码，避免把整个压缩包读进内存（大包会 OOM）。
  Future<LocalComic> importArchive(String archivePath, {String? title}) async {
    final input = InputFileStream(archivePath);
    final archive = ZipDecoder().decodeBuffer(input);

    final entries = <ArchiveFile>[
      for (final f in archive.files)
        if (f.isFile && _isImage(f.name) && !f.name.startsWith('__MACOSX')) f,
    ];
    if (entries.isEmpty) {
      throw const FormatException('压缩包内没有找到图片文件');
    }

    final comicTitle = (title == null || title.isEmpty)
        ? _basenameWithoutExt(archivePath)
        : title;

    // 按「顶层目录」分组；顶层图片单独收集。
    final grouped = <String, List<ArchiveFile>>{};
    final topLevel = <ArchiveFile>[];
    for (final f in entries) {
      final segs = f.name.split('/').where((s) => s.isNotEmpty).toList();
      if (segs.length <= 1) {
        topLevel.add(f);
      } else {
        final key = segs.sublist(0, segs.length - 1).join('/');
        grouped.putIfAbsent(key, () => []).add(f);
      }
    }

    final comicId = _newComicId();
    final comicDir = Directory(p.join(baseDir.path, comicId));
    await comicDir.create(recursive: true);

    final chapters = <LocalChapter>[];
    String? coverPath;
    var chapterNo = 0;

    if (grouped.isNotEmpty) {
      final keys = grouped.keys.toList()..sort(naturalCompare);
      for (final key in keys) {
        final files = grouped[key]!..sort((a, b) => naturalCompare(a.name, b.name));
        chapterNo++;
        final pages = await _writeChapter(comicDir, comicId, chapterNo, files);
        if (pages.isNotEmpty) {
          coverPath ??= pages.first;
          chapters.add(LocalChapter(name: _chapterName(key), pages: pages));
        }
      }
      if (topLevel.isNotEmpty) {
        topLevel.sort((a, b) => naturalCompare(a.name, b.name));
        chapterNo++;
        final pages = await _writeChapter(comicDir, comicId, chapterNo, topLevel);
        if (pages.isNotEmpty) {
          coverPath ??= pages.first;
          chapters.add(LocalChapter(name: '其他', pages: pages));
        }
      }
    } else {
      topLevel.sort((a, b) => naturalCompare(a.name, b.name));
      final pages = await _writeChapter(comicDir, comicId, 1, topLevel);
      if (pages.isNotEmpty) {
        coverPath = pages.first;
        chapters.add(LocalChapter(name: '第 1 话', pages: pages));
      }
    }

    if (chapters.isEmpty) {
      throw const FormatException('未能解析出任何章节');
    }

    final comic = LocalComic(
      id: comicId,
      title: comicTitle,
      coverPath: coverPath ?? '',
      chapters: chapters,
      addedAt: DateTime.now(),
    );
    await _appendToLibrary(comic);
    return comic;
  }

  /// 导入多张图片作为单章漫画。
  Future<LocalComic> importImages(List<String> imagePaths, {required String title}) async {
    final paths = [...imagePaths]..sort(naturalCompare);
    if (paths.isEmpty) {
      throw const FormatException('没有可导入的图片');
    }
    final comicId = _newComicId();
    final comicDir = Directory(p.join(baseDir.path, comicId));
    await comicDir.create(recursive: true);
    final chDir = Directory(p.join(comicDir.path, 'ch01'));
    await chDir.create(recursive: true);

    final relPages = <String>[];
    for (var i = 0; i < paths.length; i++) {
      final bytes = await File(paths[i]).readAsBytes();
      final outName = '${(i + 1).toString().padLeft(4, '0')}${_ext(paths[i])}';
      final outPath = p.join(chDir.path, outName);
      await File(outPath).writeAsBytes(bytes);
      relPages.add(p.join(comicId, 'ch01', outName));
    }

    final comic = LocalComic(
      id: comicId,
      title: title.isEmpty ? '本地漫画 ${DateTime.now().millisecondsSinceEpoch}' : title,
      coverPath: relPages.first,
      chapters: [LocalChapter(name: '第 1 话', pages: relPages)],
      addedAt: DateTime.now(),
    );
    await _appendToLibrary(comic);
    return comic;
  }

  // ---- 删除 / 进度 ----

  Future<void> remove(String comicId) async {
    final comics = await loadLibrary();
    await _saveLibrary(comics.where((c) => c.id != comicId).toList());
    final dir = Directory(p.join(baseDir.path, comicId));
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  Future<void> updateProgress(String comicId, int pageIndex) async {
    final comics = await loadLibrary();
    final idx = comics.indexWhere((c) => c.id == comicId);
    if (idx < 0) return;
    comics[idx] = comics[idx].copyWith(lastPage: pageIndex);
    await _saveLibrary(comics);
  }

  // ---- 内部工具 ----

  String _newComicId() => 'c${DateTime.now().millisecondsSinceEpoch}';

  Future<List<String>> _writeChapter(
    Directory comicDir,
    String comicId,
    int chapterNo,
    List<ArchiveFile> files,
  ) async {
    final dirName = 'ch${chapterNo.toString().padLeft(2, '0')}';
    final chDir = Directory(p.join(comicDir.path, dirName));
    await chDir.create(recursive: true);
    final relPages = <String>[];
    for (var i = 0; i < files.length; i++) {
      final data = files[i].content;
      if (data is! List<int>) continue;
      final outName = '${(i + 1).toString().padLeft(4, '0')}${_ext(files[i].name)}';
      final outPath = p.join(chDir.path, outName);
      await File(outPath).writeAsBytes(data);
      relPages.add(p.join(comicId, dirName, outName));
    }
    return relPages;
  }

  static bool _isImage(String name) {
    final n = name.toLowerCase();
    return n.endsWith('.jpg') ||
        n.endsWith('.jpeg') ||
        n.endsWith('.png') ||
        n.endsWith('.webp') ||
        n.endsWith('.gif') ||
        n.endsWith('.bmp');
  }

  static String _ext(String name) {
    final i = name.lastIndexOf('.');
    if (i < 0) return '.jpg';
    return name.substring(i).toLowerCase();
  }

  static String _basenameWithoutExt(String path) {
    final base = path.split(RegExp(r'[/\\]')).last;
    final i = base.lastIndexOf('.');
    return i > 0 ? base.substring(0, i) : base;
  }

  static String _chapterName(String key) {
    final segs = key.split('/').where((s) => s.isNotEmpty).toList();
    return segs.isEmpty ? '第 1 话' : segs.last;
  }
}

/// 数字感知的自然排序：`第2页` < `第10页`。
int naturalCompare(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final pa = re.allMatches(a).toList();
  final pb = re.allMatches(b).toList();
  final n = pa.length < pb.length ? pa.length : pb.length;
  for (var i = 0; i < n; i++) {
    final sa = pa[i].group(0)!;
    final sb = pb[i].group(0)!;
    final numA = int.tryParse(sa);
    final numB = int.tryParse(sb);
    if (numA != null && numB != null) {
      if (numA != numB) return numA.compareTo(numB);
    } else {
      final c = sa.toLowerCase().compareTo(sb.toLowerCase());
      if (c != 0) return c;
    }
  }
  return pa.length.compareTo(pb.length);
}
