import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manku/data/repository.dart';
import 'package:manku/state/app_state.dart';
import 'package:manku/storage/library_store.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 内存假数据源：所有方法都不发网络请求，返回固定数据或抛出指定异常。
class FakeApi implements ManhuakuApi {
  FakeApi({
    this.searchResults = defaultSearchResults,
    this.detail = defaultDetail,
    this.chapterPages = defaultChapterPages,
    this.lines = defaultLines,
    this.searchError,
    this.detailError,
    this.pagesError,
  });

  final List<ComicSummary> searchResults;
  final ComicDetail detail;
  final ChapterPages chapterPages;
  final List<SourceLine> lines;
  final Object? searchError;
  final Object? detailError;
  final Object? pagesError;

  int searchCalls = 0;
  int comicCalls = 0;
  int pagesCalls = 0;

  static const List<ComicSummary> defaultSearchResults = [
    ComicSummary(id: 'c1', title: '海贼王', cover: '', latest: '第12话'),
    ComicSummary(id: 'c2', title: '火影忍者', cover: '', latest: '第5话'),
  ];

  static const ComicDetail defaultDetail = ComicDetail(
    id: 'c1',
    title: '海贼王',
    status: '连载中',
    author: '尾田荣一郎',
    type: '冒险',
    updated: '2026-12-01',
    description: '这是一段用于测试的漫画简介。',
    chapters: [
      Chapter(id: 'ch1', name: '第1话', index: 1),
      Chapter(id: 'ch2', name: '第2话', index: 2),
      Chapter(id: 'ch3', name: '第3话', index: 3),
    ],
  );

  static const ChapterPages defaultChapterPages = ChapterPages(
    total: 2,
    baseUrl: 'https://image1.manhuaku.com.cn',
    images: [
      'https://www.manhuaku.com.cn/p/1.jpg',
      'https://www.manhuaku.com.cn/p/2.jpg',
    ],
  );

  static const List<SourceLine> defaultLines = [
    SourceLine(
      id: 1,
      name: '主线路',
      url: 'https://image1.manhuaku.com.cn',
      isDefault: true,
    ),
    SourceLine(id: 2, name: '备用2', url: 'https://us1.manhuaku.com.cn'),
  ];

  @override
  Future<List<ComicSummary>> search(String keyword, {int page = 1}) async {
    searchCalls++;
    final error = searchError;
    if (error != null) throw error;
    return searchResults;
  }

  @override
  Future<ComicDetail> comic(String comicId) async {
    comicCalls++;
    final error = detailError;
    if (error != null) throw error;
    return detail;
  }

  @override
  Future<ChapterPages> pages(String comicId, String chapterId) async {
    pagesCalls++;
    final error = pagesError;
    if (error != null) throw error;
    return chapterPages;
  }

  @override
  Future<List<SourceLine>> sourceLines() async => lines;
}

/// 构造一个已 init 的 AppState（SharedPreferences 用内存 mock）。
Future<AppState> buildAppState({ComicRepository? repository}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final repo = repository ?? ComicRepository(api: FakeApi());
  final state = AppState(repository: repo, store: LibraryStore());
  await state.init();
  return state;
}

/// 给页面套上 Provider + MaterialApp；页面构造仍显式传参。
Widget wrapWithApp(Widget child, AppState state) {
  return ChangeNotifierProvider<AppState>.value(
    value: state,
    child: MaterialApp(home: child),
  );
}

/// 放大测试视口，避免 Sliver 列表内容在默认 800x600 下没被构建。
void useTallScreen(WidgetTester tester, {Size size = const Size(800, 1000)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
