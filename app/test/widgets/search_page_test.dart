import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manku/data/repository.dart';
import 'package:manku/features/detail/detail_page.dart';
import 'package:manku/features/search/search_page.dart';

import 'test_support.dart';

void main() {
  testWidgets('输入关键词经 450ms 防抖后渲染结果，点卡片进入详情', (tester) async {
    final api = FakeApi();
    final repository = ComicRepository(api: api);
    final app = await buildAppState(repository: repository);

    await tester.pumpWidget(
      wrapWithApp(SearchPage(repository: repository), app),
    );

    // 还没搜索时是「发现漫画」引导态。
    expect(find.text('发现漫画'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '海贼');
    // 小于防抖时间不应该发请求。
    await tester.pump(const Duration(milliseconds: 200));
    expect(api.searchCalls, 0);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(api.searchCalls, 1);
    expect(find.text('海贼王'), findsOneWidget);
    expect(find.text('第12话'), findsOneWidget);
    expect(find.text('火影忍者'), findsOneWidget);
    expect(find.text('第5话'), findsOneWidget);

    await tester.tap(find.text('海贼王'));
    await tester.pumpAndSettle();

    expect(find.byType(DetailPage), findsOneWidget);
  });

  testWidgets('搜索无结果时显示空态', (tester) async {
    final api = FakeApi(searchResults: const []);
    final repository = ComicRepository(api: api);
    final app = await buildAppState(repository: repository);

    await tester.pumpWidget(
      wrapWithApp(SearchPage(repository: repository), app),
    );

    await tester.enterText(find.byType(TextField), '不存在的书');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(find.text('没有找到「不存在的书」'), findsOneWidget);
    expect(find.text('换个关键词再试试'), findsOneWidget);
  });

  testWidgets('搜索异常时显示错误态并可重试', (tester) async {
    final api = FakeApi(searchError: Exception('boom'));
    final repository = ComicRepository(api: api);
    final app = await buildAppState(repository: repository);

    await tester.pumpWidget(
      wrapWithApp(SearchPage(repository: repository), app),
    );

    await tester.enterText(find.byType(TextField), '海贼');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(find.text('搜索失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(api.searchCalls, 1);
  });
}
