import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:provider/provider.dart';

import '../../config/build_config.dart';
import '../../data/repository.dart';
import '../../domain/library_models.dart';
import '../../state/app_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../sources/no_source_view.dart';
import '../sources/source_import_page.dart';


/// 阅读器：横向翻页 + 双指缩放 + 页码 HUD + 上一话/下一话 + 失败重试/切线路。
///
/// 会通过 [AppState.recordHistory] 记录阅读进度（翻页、切章节、退出时）。
class ReaderPage extends StatefulWidget {
  const ReaderPage({
    super.key,
    required this.comicId,
    required this.comicTitle,
    required this.chapters,
    required this.initialChapterIndex,
    required this.repository,
    this.cover = '',
    this.initialPage = 1,
  });

  final String comicId;
  final String comicTitle;
  final String cover;
  final List<Chapter> chapters;
  final int initialChapterIndex;

  /// 1-based 起始页码（来自历史记录）。
  final int initialPage;
  final ComicRepository repository;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  late int _chapterIndex;
  late int _page;
  late final PageController _pageController;
  final ScrollController _scrollController = ScrollController();

  /// 0 = 横向翻页；1 = 条漫（纵向连续滚动）。
  int _readingMode = 0;

  List<String>? _urls;
  bool _loading = true;
  String? _error;
  int _lineId = 0;
  bool _chromeVisible = true;

  bool _started = false;
  AppState? _app;

  /// 下一次加载完成后要跳到的页码（1-based）。
  int _pendingPage = 1;

  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    final chapterCount = widget.chapters.length;
    _chapterIndex = chapterCount == 0
        ? 0
        : widget.initialChapterIndex.clamp(0, chapterCount - 1).toInt();
    _page = widget.initialPage < 1 ? 0 : widget.initialPage - 1;
    _pendingPage = widget.initialPage < 1 ? 1 : widget.initialPage;
    _pageController = PageController(initialPage: _page);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _app = context.read<AppState>();
    _lineId = _app!.settings.lineId;
    _readingMode = _app!.settings.readingMode == 1 ? 1 : 0;
    // 首屏：_loading 已在 initState 置 true，直接发请求。
    _fetch();
  }

  @override
  void dispose() {
    _recordHistory();
    _pageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadChapter(int index, {int page = 1}) async {
    final chapterCount = widget.chapters.length;
    setState(() {
      _chapterIndex = chapterCount == 0
          ? 0
          : index.clamp(0, chapterCount - 1).toInt();
      _pendingPage = page < 1 ? 1 : page;
      _loading = true;
      _error = null;
      _urls = null;
    });
    await _fetch();
  }

  Future<void> _fetch() async {
    final requestId = ++_requestId;
    if (widget.chapters.isEmpty) {
      setState(() {
        _loading = false;
        _error = '没有可阅读的章节';
      });
      return;
    }
    final chapter = widget.chapters[_chapterIndex];
    try {
      final pages = await widget.repository.pages(widget.comicId, chapter.id);
      // 每次开始读一章：自动测速（60 秒内复用上次结果），选最快线路。
      if (_lineId == 0 && pages.images.isNotEmpty) {
        await widget.repository.maybeSpeedTest(
          probeUrls: pages.images.take(1).toList(),
        );
      }
      final urls = <String>[];
      for (final raw in pages.images) {
        urls.add(
          await widget.repository.resolveImageUrl(raw, lineId: _lineId),
        );
      }
      if (!mounted || requestId != _requestId) return;
      if (urls.isEmpty) {
        setState(() {
          _loading = false;
          _error = '本章没有图片';
        });
        return;
      }
      final target = (_pendingPage - 1).clamp(0, urls.length - 1).toInt();
      setState(() {
        _urls = urls;
        _page = target;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _readingMode == 1 || !_pageController.hasClients) {
          return;
        }
        _pageController.jumpToPage(target);
      });
      // 后台整话预取：并发 3，翻到后面基本秒开，回滑直接命中缓存。
      widget.repository.prefetchChapter(urls, lineId: _lineId);
      _recordHistory();
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loading = false;
        _error = describeError(error);
      });
    }
  }

  String get _chapterName =>
      widget.chapters.isEmpty ? '' : widget.chapters[_chapterIndex].name;

  bool get _hasPrevChapter => _chapterIndex > 0;

  bool get _hasNextChapter => _chapterIndex < widget.chapters.length - 1;

  void _recordHistory() {
    final app = _app;
    if (app == null || widget.chapters.isEmpty) return;
    final chapter = widget.chapters[_chapterIndex];
    app.recordHistory(
      comicId: widget.comicId,
      title: widget.comicTitle,
      cover: widget.cover,
      chapterId: chapter.id,
      chapterName: chapter.name,
      page: _page + 1,
      total: _urls?.length ?? 0,
    );
  }

  void _switchChapter(int delta) {
    final next = _chapterIndex + delta;
    if (next < 0 || next >= widget.chapters.length) return;
    _loadChapter(next);
  }

  Future<void> _cycleLine() async {
    final lines = await widget.repository.lines();
    if (!mounted || lines.isEmpty) return;
    final current = lines.indexWhere((line) => line.id == _lineId);
    final next = lines[(current + 1) % lines.length];
    setState(() => _lineId = next.id);
    await _loadChapter(_chapterIndex, page: _page + 1);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已切换到线路：${next.name}')));
  }

  void _previousPage() {
    if (_loading || _urls == null) return;
    if (_readingMode == 1) {
      final step = MediaQuery.sizeOf(context).height * 0.85;
      final target = (_scrollController.hasClients
              ? _scrollController.offset - step
              : 0.0)
          .clamp(0.0, double.infinity);
      _scrollController.animateTo(target,
          duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
      return;
    }
    if (_page > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    } else if (_hasPrevChapter) {
      _switchChapter(-1);
    } else {
      _toast('已经是第一页了');
    }
  }

  void _nextPage() {
    if (_loading || _urls == null) return;
    if (_readingMode == 1) {
      final step = MediaQuery.sizeOf(context).height * 0.85;
      final target = (_scrollController.hasClients
              ? _scrollController.offset + step
              : step)
          .clamp(0.0, _scrollController.hasClients
              ? _scrollController.position.maxScrollExtent
              : double.infinity);
      _scrollController.animateTo(target,
          duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
      return;
    }
    if (_page < _urls!.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    } else if (_hasNextChapter) {
      _switchChapter(1);
    } else {
      _toast('已经是最后一页了');
    }
  }

  void _toggleReadingMode() {
    setState(() => _readingMode = _readingMode == 1 ? 0 : 1);
    final app = _app;
    if (app != null) {
      app.updateSettings(AppSettings(
        lineId: app.settings.lineId,
        readingMode: _readingMode,
      ));
    }
    _toast(_readingMode == 1 ? '已切换为条漫模式' : '已切换为翻页模式');
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _handleTap(TapUpDetails details) {
    final width = MediaQuery.sizeOf(context).width;
    final x = details.localPosition.dx;
    if (x < width * 0.28) {
      _previousPage();
    } else if (x > width * 0.72) {
      _nextPage();
    } else {
      setState(() => _chromeVisible = !_chromeVisible);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: _buildContent()),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_chromeVisible,
              child: AnimatedOpacity(
                opacity: _chromeVisible ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: _buildTopBar(),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !_chromeVisible,
              child: AnimatedOpacity(
                opacity: _chromeVisible ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: _buildBottomBar(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (!widget.repository.hasSource) {
      return NoSourceView(
        onDark: true,
        title: kPureReader ? '还没有数据源' : '数据源已不可用',
        message: kPureReader
            ? '导入一个 JSON 数据源后，就可以继续阅读了。'
            : '请检查网络后重试。',
        onImport: kPureReader
            ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SourceImportPage(),
                  ),
                )
            : null,
      );
    }
    if (_loading) {
      return const LoadingView(message: '正在加载图片…', color: Colors.white70);
    }
    final error = _error;
    if (error != null) {
      return ErrorView(
        title: '章节加载失败',
        message: error,
        color: Colors.white,
        onRetry: () => _loadChapter(_chapterIndex, page: _page + 1),
        extra: OutlinedButton.icon(
          onPressed: _cycleLine,
          icon: const Icon(Icons.swap_horiz, size: 18),
          label: const Text('切换线路'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white70,
            side: const BorderSide(color: Colors.white38),
          ),
        ),
      );
    }
    final urls = _urls;
    if (urls == null || urls.isEmpty) {
      return const Center(
        child: Text('暂无图片', style: TextStyle(color: Colors.white70)),
      );
    }
    if (_readingMode == 1) {
      return _buildWebtoon(urls);
    }
    return PageView.builder(
      controller: _pageController,
      itemCount: urls.length,
      onPageChanged: (index) {
        setState(() => _page = index);
        _recordHistory();
        widget.repository.prefetch(urls, lineId: _lineId, around: index);
      },
      itemBuilder: (context, index) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: _handleTap,
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: SizedBox.expand(
              child: _ReaderImage(
                key: ValueKey('$_chapterIndex-$index-$_lineId'),
                url: urls[index],
                repository: widget.repository,
                lineId: _lineId,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWebtoon(List<String> urls) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: (_) => setState(() => _chromeVisible = !_chromeVisible),
      child: ListView.builder(
        controller: _scrollController,
        itemCount: urls.length,
        cacheExtent: 4000,
        padding: EdgeInsets.zero,
        itemBuilder: (context, index) {
          widget.repository.prefetch(urls, lineId: _lineId, around: index);
          return _ReaderImage(
            key: ValueKey('webtoon-$_chapterIndex-$index-$_lineId'),
            url: urls[index],
            repository: widget.repository,
            lineId: _lineId,
            fit: BoxFit.fitWidth,
          );
        },
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.black87, Colors.transparent],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 12, 20),
          child: Row(
            children: [
              IconButton(
                tooltip: '返回',
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _chapterName.isEmpty ? widget.comicTitle : _chapterName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_chapterName.isNotEmpty)
                      Text(
                        widget.comicTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: _readingMode == 1 ? '切换为翻页模式' : '切换为条漫模式',
                icon: Icon(
                  _readingMode == 1
                      ? Icons.swap_horiz
                      : Icons.view_day_outlined,
                  color: Colors.white,
                ),
                onPressed: _toggleReadingMode,
              ),
              IconButton(
                tooltip: '阅读历史',
                icon: const Icon(Icons.history, color: Colors.white),
                onPressed: () =>
                    Navigator.of(context).popUntil((route) => route.isFirst),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_page + 1} / ${_urls?.length ?? 0}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    final total = _urls?.length ?? 0;
    final progress = total == 0 ? 0.0 : (_page + 1) / total;
    final buttonStyle = TextButton.styleFrom(
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white30,
    );
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.transparent, Colors.black87],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      style: buttonStyle,
                      onPressed:
                          _hasPrevChapter ? () => _switchChapter(-1) : null,
                      icon: const Icon(Icons.skip_previous, size: 20),
                      label: Text(
                        _hasPrevChapter
                            ? widget.chapters[_chapterIndex - 1].name
                            : '已是第一话',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      style: buttonStyle,
                      onPressed:
                          _hasNextChapter ? () => _switchChapter(1) : null,
                      icon: const Icon(Icons.skip_next, size: 20),
                      label: Text(
                        _hasNextChapter
                            ? widget.chapters[_chapterIndex + 1].name
                            : '已是最后一话',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3,
                  backgroundColor: Colors.white24,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(Colors.white70),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 单页图片：直接走 repository.fetchImage（带浏览器 UA、超时、多线路轮换）。
class _ReaderImage extends StatefulWidget {
  const _ReaderImage({
    super.key,
    required this.url,
    required this.repository,
    required this.lineId,
    this.fit = BoxFit.contain,
  });

  final String url;
  final ComicRepository repository;
  final int lineId;
  final BoxFit fit;

  @override
  State<_ReaderImage> createState() => _ReaderImageState();
}

class _ReaderImageState extends State<_ReaderImage> {
  Uint8List? _bytes;
  bool _downloading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _download();
  }

  @override
  void didUpdateWidget(covariant _ReaderImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _bytes = null;
      _error = null;
      _download();
    }
  }

  Future<void> _download() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _error = null;
    });
    try {
      final bytes = await widget.repository.fetchImageCached(
        widget.url,
        lineId: widget.lineId,
      );
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _downloading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = describeError(error);
        _downloading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: widget.fit,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _downloading ? null : _download,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white70,
                side: const BorderSide(color: Colors.white38),
              ),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    return const Center(
      child: SizedBox(
        width: 26,
        height: 26,
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          color: Colors.white70,
        ),
      ),
    );
  }
}
