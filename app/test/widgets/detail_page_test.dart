import 'package:flutter_test/flutter_test.dart';
import 'package:manku/data/repository.dart';
import 'package:manku/features/detail/detail_page.dart';

import 'test_support.dart';

void main() {
  testWidgets('详情页渲染 3 话章节，收藏后 AppState.shelf 增加该书', (tester) async {
    useTallScreen(tester);
    final api = FakeApi();
    final repository = ComicRepository(api: api);
    final app = await buildAppState(repository: repository);

    await tester.pumpWidget(
      wrapWithApp(
        DetailPage(comicId: 'c1', repository: repository),
        app,
      ),
    );
    await tester.pumpAndSettle();

    expect(api.comicCalls, 1);
    expect(find.text('第1话'), findsOneWidget);
    expect(find.text('第2话'), findsOneWidget);
    expect(find.text('第3话'), findsOneWidget);
    expect(find.text('加入书架'), findsOneWidget);

    // 默认倒序：最新章节在最上面。
    double topOf(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(topOf('第3话'), lessThan(topOf('第1话')));

    // 收藏：按钮文案变化，AppState 里出现这本书。
    await tester.tap(find.text('加入书架'));
    await tester.pump();

    expect(app.isOnShelf('c1'), isTrue);
    expect(app.shelf.single.title, '海贼王');
    expect(find.text('已在书架'), findsOneWidget);
  });

  testWidgets('章节列表可在倒序/正序之间切换', (tester) async {
    useTallScreen(tester);
    final api = FakeApi();
    final repository = ComicRepository(api: api);
    final app = await buildAppState(repository: repository);

    await tester.pumpWidget(
      wrapWithApp(
        DetailPage(comicId: 'c1', repository: repository),
        app,
      ),
    );
    await tester.pumpAndSettle();

    double topOf(String name) => tester.getTopLeft(find.text(name)).dy;

    // 默认倒序。
    expect(find.text('倒序'), findsOneWidget);
    expect(topOf('第3话'), lessThan(topOf('第1话')));

    await tester.tap(find.text('倒序'));
    await tester.pump();

    // 切换成正序。
    expect(find.text('正序'), findsOneWidget);
    expect(topOf('第1话'), lessThan(topOf('第3话')));
  });
}
