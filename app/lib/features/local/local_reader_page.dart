/// 本地漫画阅读器：把所有章节的页拼成一个连续 PageView，
/// 支持左右翻页、点按切换沉浸模式、双指缩放（放大后可拖动）。
library;

import 'dart:io';

import 'package:flutter/material.dart';

import '../../domain/local_models.dart';
import '../../storage/local_store.dart';

class LocalReaderPage extends StatefulWidget {
  const LocalReaderPage({
    super.key,
    required this.store,
    required this.comic,
    this.initialPage = 0,
  });

  final LocalStore store;
  final LocalComic comic;

  /// 起始全局页索引（0-based，跨章节连续编号）。
  final int initialPage;

  @override
  State<LocalReaderPage> createState() => _LocalReaderPageState();
}

/// 一页的定位信息。
class _PageRef {
  const _PageRef({
    required this.chapterIndex,
    required this.pageInChapter,
    required this.totalInChapter,
    required this.chapterName,
    required this.path,
  });

  final int chapterIndex;
  final int pageInChapter;
  final int totalInChapter;
  final String chapterName;
  final String path;
}

class _LocalReaderPageState extends State<LocalReaderPage> {
  late final List<_PageRef> _pages;
  late final PageController _controller;
  int _pageIndex = 0;
  bool _immersive = false;

  @override
  void initState() {
    super.initState();
    _pages = _buildPages();
    _pageIndex = _pages.isEmpty
        ? 0
        : widget.initialPage.clamp(0, _pages.length - 1);
    _controller = PageController(initialPage: _pageIndex);
  }

  @override
  void dispose() {
    // 退出时把进度写回索引（fire-and-forget，不阻塞页面关闭）。
    widget.store.updateProgress(widget.comic.id, _pageIndex);
    _controller.dispose();
    super.dispose();
  }

  List<_PageRef> _buildPages() {
    final list = <_PageRef>[];
    for (var ci = 0; ci < widget.comic.chapters.length; ci++) {
      final ch = widget.comic.chapters[ci];
      for (var pi = 0; pi < ch.pages.length; pi++) {
        list.add(_PageRef(
          chapterIndex: ci,
          pageInChapter: pi + 1,
          totalInChapter: ch.pages.length,
          chapterName: ch.name,
          path: widget.store.abs(ch.pages[pi]),
        ));
      }
    }
    return list;
  }

  void _toggleImmersive() {
    setState(() => _immersive = !_immersive);
  }

  @override
  Widget build(BuildContext context) {
    if (_pages.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.comic.title)),
        body: const Center(child: Text('没有可阅读的页面')),
      );
    }
    final ref = _pages[_pageIndex];
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: _pages.length,
            onPageChanged: (i) => setState(() => _pageIndex = i),
            itemBuilder: (context, i) => _ZoomablePage(
              key: ValueKey(_pages[i].path),
              path: _pages[i].path,
              onTap: _toggleImmersive,
            ),
          ),
          if (!_immersive) ...[
            _TopBar(
              comicTitle: widget.comic.title,
              chapterName: ref.chapterName,
            ),
            _BottomBar(
              chapterName: ref.chapterName,
              pageInChapter: ref.pageInChapter,
              totalInChapter: ref.totalInChapter,
              globalIndex: _pageIndex + 1,
              globalTotal: _pages.length,
            ),
          ],
        ],
      ),
    );
  }
}

/// 单页：未放大时横滑翻页，放大后可拖动查看细节。
///
/// 关键点：`InteractiveViewer` 默认会吃掉横向拖动手势导致翻页失效，
/// 因此只在缩放比例 > 1 时才启用平移。
class _ZoomablePage extends StatefulWidget {
  const _ZoomablePage({super.key, required this.path, required this.onTap});

  final String path;
  final VoidCallback onTap;

  @override
  State<_ZoomablePage> createState() => _ZoomablePageState();
}

class _ZoomablePageState extends State<_ZoomablePage> {
  final TransformationController _tc = TransformationController();
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _tc.addListener(_onTransform);
  }

  @override
  void dispose() {
    _tc.removeListener(_onTransform);
    _tc.dispose();
    super.dispose();
  }

  void _onTransform() {
    final zoomed = _tc.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _zoomed) {
      setState(() => _zoomed = zoomed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // 解码宽度限制在屏幕宽度的 2 倍：足够放大看清细节，又不会为长条图撑爆内存。
    final cacheWidth = (width * 2).round();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _zoomed
          ? () {
              _tc.value = Matrix4.identity();
            }
          : widget.onTap,
      child: InteractiveViewer(
        transformationController: _tc,
        maxScale: 5,
        panEnabled: _zoomed,
        scaleEnabled: true,
        child: Center(
          child: Image.file(
            File(widget.path),
            fit: BoxFit.contain,
            gaplessPlayback: true,
            cacheWidth: cacheWidth,
            errorBuilder: (_, __, ___) => const Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: Colors.white38,
                size: 48,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.comicTitle, required this.chapterName});

  final String comicTitle;
  final String chapterName;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xB3000000), Color(0x00000000)],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        comicTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        chapterName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.chapterName,
    required this.pageInChapter,
    required this.totalInChapter,
    required this.globalIndex,
    required this.globalTotal,
  });

  final String chapterName;
  final int pageInChapter;
  final int totalInChapter;
  final int globalIndex;
  final int globalTotal;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0xB3000000), Color(0x00000000)],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    '$chapterName · $pageInChapter / $totalInChapter 页',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$globalIndex / $globalTotal',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
