@Tags(['live'])
library;

import 'package:mhk_source/mhk_source.dart';
import 'package:test/test.dart';

/// 真实站点连通性测试：默认跳过，本地可用 `dart test -t live` 手动跑。
void main() {
  final api = ManhuakuClient();

  test('搜索「海贼」', () async {
    final results = await api.search('海贼');
    expect(results, isNotEmpty);
    expect(results.first.id, isNotEmpty);
    expect(results.first.title, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('详情 1064 含完整章节表', () async {
    final comic = await api.comic('1064');
    expect(comic.title, isNotEmpty);
    expect(comic.chapters.length, greaterThan(12));
    expect(comic.chapters.first.index, 1);
  }, timeout: const Timeout(Duration(seconds: 120)));

  test('章节 1064-215596 有图片', () async {
    final pages = await api.pages('1064', '215596');
    expect(pages.total, greaterThan(0));
    expect(pages.images, hasLength(pages.total));
    expect(pages.images.first, contains('.webp'));
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('图床线路接口', () async {
    final lines = await api.sourceLines();
    expect(lines, isNotEmpty);
    expect(lines.any((l) => l.isDefault), isTrue);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
