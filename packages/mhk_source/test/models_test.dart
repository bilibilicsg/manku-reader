import 'package:mhk_source/mhk_source.dart';
import 'package:test/test.dart';

void main() {
  test('ComicDetail JSON roundtrip', () {
    const d = ComicDetail(
      id: '1064',
      title: '测试作品',
      status: '已完结',
      author: '作者',
      chapters: [Chapter(id: '1', name: '第01话', index: 1)],
    );
    final back = ComicDetail.fromJson(d.toJson());
    expect(back.title, '测试作品');
    expect(back.chapters.single.name, '第01话');
  });
}
