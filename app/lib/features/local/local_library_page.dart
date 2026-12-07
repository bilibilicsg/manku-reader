/// 本地漫画库：导入 zip/cbz/图片、查看、删除、继续阅读。
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../design/design.dart';
import '../../domain/local_models.dart';
import '../../storage/local_store.dart';
import '../../widgets/app_section_header.dart';
import '../../widgets/empty_view.dart';
import 'local_reader_page.dart';

class LocalLibraryPage extends StatefulWidget {
  const LocalLibraryPage({super.key});

  @override
  State<LocalLibraryPage> createState() => _LocalLibraryPageState();
}

class _LocalLibraryPageState extends State<LocalLibraryPage> {
  LocalStore? _store;
  List<LocalComic> _comics = const [];
  bool _loading = true;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final store = await LocalStore.open();
    final comics = await store.loadLibrary();
    if (!mounted) return;
    setState(() {
      _store = store;
      _comics = comics;
      _loading = false;
    });
  }

  Future<void> _reload() async {
    final store = _store;
    if (store == null) return;
    final comics = await store.loadLibrary();
    if (!mounted) return;
    setState(() => _comics = comics);
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _importArchives() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip', 'cbz'],
      allowMultiple: true,
    );
    if (result == null || _store == null) return;
    setState(() => _importing = true);
    try {
      var count = 0;
      for (final f in result.files) {
        final path = f.path;
        if (path == null) continue;
        await _store!.importArchive(path);
        count++;
      }
      await _reload();
      _showSnack(count > 0 ? '已导入 $count 部漫画' : '没有可导入的文件');
    } catch (e) {
      _showSnack('导入失败：$e');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _importImages() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
    );
    if (result == null || _store == null) return;
    final paths = result.files
        .map((f) => f.path)
        .whereType<String>()
        .toList();
    if (paths.isEmpty) return;
    final title = await _askTitle();
    if (title == null) return;
    setState(() => _importing = true);
    try {
      await _store!.importImages(paths, title: title);
      await _reload();
      _showSnack('已导入《$title》');
    } catch (e) {
      _showSnack('导入失败：$e');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<String?> _askTitle() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('漫画标题'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '给这部漫画起个名字'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('导入'),
          ),
        ],
      ),
    );
  }

  void _open(LocalComic comic) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => LocalReaderPage(
              store: _store!,
              comic: comic,
              initialPage: comic.lastPage,
            ),
          ),
        )
        .then((_) => _reload());
  }

  Future<void> _confirmRemove(LocalComic comic) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除本地漫画'),
        content: Text('确定删除《${comic.title}》吗？会同时删除已解压的图片文件。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || _store == null) return;
    await _store!.remove(comic.id);
    await _reload();
    _showSnack('已删除');
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_comics.isEmpty) {
      body = EmptyView(
        icon: Icons.folder_zip_outlined,
        brand: true,
        title: '还没有本地漫画',
        message: '导入下载好的 zip / cbz 漫画包，或直接选一组图片，就能离线阅读',
        action: _buildImportButtons(),
      );
    } else {
      body = CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: AppSectionHeader(
              title: '本地漫画',
              subtitle: '共 ${_comics.length} 部',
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
                  final comic = _comics[index];
                  return _LocalTile(
                    comic: comic,
                    store: _store!,
                    onOpen: () => _open(comic),
                    onRemove: () => _confirmRemove(comic),
                  );
                },
                childCount: _comics.length,
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('本地漫画'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.add),
            tooltip: '导入',
            onSelected: (v) {
              if (v == 'zip') _importArchives();
              if (v == 'img') _importImages();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'zip',
                child: ListTile(
                  leading: Icon(Icons.archive_outlined),
                  title: Text('导入 zip / cbz'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'img',
                child: ListTile(
                  leading: Icon(Icons.photo_library_outlined),
                  title: Text('导入图片（单话）'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: body,
      floatingActionButton: _comics.isEmpty || _loading
          ? null
          : FloatingActionButton(
              onPressed: _importing ? null : _importArchives,
              child: _importing
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    )
                  : const Icon(Icons.add),
            ),
    );
  }

  Widget _buildImportButtons() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.icon(
          onPressed: _importing ? null : _importArchives,
          icon: const Icon(Icons.archive_outlined, size: 18),
          label: const Text('导入 zip / cbz'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _importing ? null : _importImages,
          icon: const Icon(Icons.photo_library_outlined, size: 18),
          label: const Text('导入图片'),
        ),
      ],
    );
  }
}

class _LocalTile extends StatelessWidget {
  const _LocalTile({
    required this.comic,
    required this.store,
    required this.onOpen,
    required this.onRemove,
  });

  final LocalComic comic;
  final LocalStore store;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  String get _meta {
    final ch = comic.chapters.length;
    return '$ch 话 · ${comic.totalPages} 页';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                          alpha: Theme.of(context).brightness == Brightness.dark
                              ? 0.35
                              : 0.07,
                        ),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: MankuRadius.card,
                    child: comic.coverPath.isEmpty
                        ? const _LocalCoverPlaceholder()
                        : Image.file(
                            File(store.abs(comic.coverPath)),
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const _LocalCoverPlaceholder(),
                          ),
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
            comic.title,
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

class _LocalCoverPlaceholder extends StatelessWidget {
  const _LocalCoverPlaceholder();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.menu_book_outlined, size: 40, color: scheme.outline),
      ),
    );
  }
}
