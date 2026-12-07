import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:manku/data/repository.dart';
import 'package:manku/features/reader/reader_page.dart';
import 'package:mhk_source/mhk_source.dart';

import 'test_support.dart';

/// 图片兜底下载一律返回 404，避免测试依赖真实图片解码。
http.Client _failingImageClient() =>
    MockClient((request) async => http.Response('', 404));

void main() {
  testWidgets('阅读器点右侧翻到第 2 页并记录阅读历史', (tester) async {
    final api = FakeApi();
    final repository = ComicRepository(
      api: api,
      client: _failingImageClient(),
    );
    final app = await buildAppState(repository: repository);

    await tester.pumpWidget(
      wrapWithApp(
        ReaderPage(
          comicId: 'c1',
          comicTitle: '海贼王',
          chapters: FakeApi.defaultDetail.chapters,
          initialChapterIndex: 0,
          repository: repository,
        ),
        app,
      ),
    );

    // 等 _fetch 完成：pages + 两张图的地址解析。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(api.pagesCalls, 1);
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(app.historyFor('c1')?.page, 1);

    // 点屏幕右侧 28% 区域翻下一页（避开顶部/底部工具栏）。
    await tester.tapAt(const Offset(760, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('2 / 2'), findsOneWidget);
    expect(app.historyFor('c1')?.page, 2);
    expect(app.historyFor('c1')?.chapterId, 'ch1');
  });

  testWidgets('章节加载失败时显示错误态与重试/切换线路按钮', (tester) async {
    final api = FakeApi(pagesError: ManhuakuException('boom'));
    final repository = ComicRepository(
      api: api,
      client: _failingImageClient(),
    );
    final app = await buildAppState(repository: repository);

    await tester.pumpWidget(
      wrapWithApp(
        ReaderPage(
          comicId: 'c1',
          comicTitle: '海贼王',
          chapters: FakeApi.defaultDetail.chapters,
          initialChapterIndex: 0,
          repository: repository,
        ),
        app,
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('章节加载失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(find.text('切换线路'), findsOneWidget);
  });
}
