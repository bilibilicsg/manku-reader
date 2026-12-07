import 'dart:io';

import 'package:mhk_source/mhk_source.dart';
import 'package:test/test.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

void main() {
  late String searchHtml;
  late String detailHtml;
  late String chapterHtml;
  late String chapterDataSrcHtml;

  setUpAll(() {
    searchHtml = fixture('search.html');
    detailHtml = fixture('detail.html');
    chapterHtml = fixture('chapter.html');
    chapterDataSrcHtml = fixture('chapter_datasrc.html');
  });

  group('search', () {
    test('解析 a.book，保持网页顺序', () {
      final results = ManhuakuClient.parseSearchResults(searchHtml);
      expect(results.map((e) => e.id), ['907', '1064', '3436']);
      expect(results[0].title, '海贼王');
      expect(results[0].latest, '第1200话');
      expect(
        results[0].cover,
        'https://us2.manhuaku.com.cn/mh/9f4c0c8f0f5a4a2e8f4b6c2d1a3e5f70/cover.webp',
      );
      expect(results[1].title, '與游戲中心的少女異文化交流的故事');
      expect(results[1].cover,
          'https://us2.manhuaku.com.cn/mh/d5e77c797a5b4ee79394f53ecb927907/cover.webp');
    });

    test('非作品卡片被忽略；空页返回空列表', () {
      expect(ManhuakuClient.parseSearchResults(searchHtml).length, 3);
      expect(
        ManhuakuClient.parseSearchResults('<main><p>没有结果</p></main>'),
        isEmpty,
      );
    });
  });

  group('comic detail', () {
    test('标题/状态/作者/类型/更新/简介/封面', () {
      final detail =
          ManhuakuClient.parseComicDetail(detailHtml, '1064');
      expect(detail.id, '1064');
      expect(detail.title, '與游戲中心的少女異文化交流的故事');
      expect(detail.status, '已完结');
      expect(detail.author, '安原宏和');
      expect(detail.type, '日本漫画');
      expect(detail.updated, '2026-11-29 03:27');
      expect(detail.description,
          '在游戲中心碰到了一位異國女孩子 結果因為文化不同而產生誤解的故事');
      expect(detail.cover,
          'https://us2.manhuaku.com.cn/mh/d5e77c797a5b4ee79394f53ecb927907/cover.webp');
      // 详情页的 #chaptersList 不是完整目录，parseComicDetail 不解析章节。
      expect(detail.chapters, isEmpty);
    });

    test('最新章节链接用于拉取完整目录', () {
      expect(
        ManhuakuClient.parseLatestChapterPath(detailHtml),
        '/chapter/1064-215596.html',
      );
      expect(
        ManhuakuClient.parseLatestChapterPath('<html><body></body></html>'),
        isNull,
      );
    });
  });

  group('chapters', () {
    test('抽屉目录正序、去重、index 从 1、忽略其它作品', () {
      final chapters = ManhuakuClient.parseChapters(chapterHtml, '1064');
      expect(chapters.map((c) => c.id),
          ['87413', '87414', '87415', '87416', '181437', '215596']);
      expect(chapters.map((c) => c.index), [1, 2, 3, 4, 5, 6]);
      expect(chapters.first.name, '第01话');
      expect(chapters[3].name, '正式连载');
      expect(chapters.last.name, '第97话');
    });

    test('没有抽屉时返回空列表', () {
      expect(
        ManhuakuClient.parseChapters('<html><body></body></html>', '1064'),
        isEmpty,
      );
    });
  });

  group('pages', () {
    test('totalPages + imgBaseUrl → 1..N 个 webp', () {
      final pages = ManhuakuClient.parseChapterPages(chapterHtml);
      const base =
          'https://us2.manhuaku.com.cn/mh/d5e77c797a5b4ee79394f53ecb927907/6f76d94d-21f9-477e-ba18-4f7379759c90/';
      expect(pages.total, 11);
      expect(pages.baseUrl, base);
      expect(pages.images.length, 11);
      expect(pages.images.first, '${base}1.webp');
      expect(pages.images.last, '${base}11.webp');
    });

    test('解析失败时兜底扫 data-src', () {
      final pages = ManhuakuClient.parseChapterPages(chapterDataSrcHtml);
      expect(pages.total, 3);
      expect(pages.baseUrl, '');
      expect(pages.images, [
        'https://us2.manhuaku.com.cn/mh/hash/uuid/1.webp',
        'https://us2.manhuaku.com.cn/mh/hash/uuid/2.webp',
        'https://image1.manhuaku.com.cn/mh/hash/uuid/3.webp',
      ]);
    });

    test('完全解析不到时抛 ManhuakuException', () {
      expect(
        () => ManhuakuClient.parseChapterPages('<html></html>'),
        throwsA(isA<ManhuakuException>()),
      );
    });
  });

  group('imgBaseUrl 表达式求值', () {
    test("'A' + ('B' || 'C') + '/' → AB/", () {
      expect(
        ManhuakuClient.resolveImageBaseUrl(
            "'https://us2.manhuaku.com.cn/mh/hash/' + ('uuid-1' || '标题') + '/'"),
        'https://us2.manhuaku.com.cn/mh/hash/uuid-1/',
      );
      expect(ManhuakuClient.resolveImageBaseUrl("'A' + ('B' || 'C') + '/'"),
          'AB/');
    });

    test('单字符串自动补结尾斜杠', () {
      expect(
        ManhuakuClient.resolveImageBaseUrl("'https://us2.manhuaku.com.cn/mh/x/'"),
        'https://us2.manhuaku.com.cn/mh/x/',
      );
      expect(ManhuakuClient.resolveImageBaseUrl("'https://img.example.com/mh/x'"),
          'https://img.example.com/mh/x/');
    });
  });

  group('sourceLines', () {
    test('过滤 disabled、默认线路优先、按 sort、去尾斜杠', () {
      const json = '''
{"code":0,"data":{"lines":[
  {"id":4,"url":"https://image3.manhuaku.com.cn","sort":9},
  {"id":3,"url":"https://us2.manhuaku.com.cn/","isDefault":true},
  {"id":2,"url":"https://us1.manhuaku.com.cn","enabled":false},
  {"id":1,"url":"https://image1.manhuaku.com.cn/"},
  {"id":9,"url":"https://image9.manhuaku.com.cn","sort":1,"name":"线路九"}
]}}
''';
      final lines = ManhuakuClient.parseSourceLines(json);
      expect(lines.map((l) => l.id), [3, 1, 9, 4]);
      expect(lines.first.isDefault, isTrue);
      expect(lines.first.url, 'https://us2.manhuaku.com.cn');
      expect(lines.map((l) => l.url), [
        'https://us2.manhuaku.com.cn',
        'https://image1.manhuaku.com.cn',
        'https://image9.manhuaku.com.cn',
        'https://image3.manhuaku.com.cn',
      ]);
      expect(lines[2].name, '线路九');
      // 没有 name 时用域名兜底。
      expect(lines[0].name, 'us2.manhuaku.com.cn');
    });

    test('坏 JSON 返回空列表（由客户端兜底内置线路）', () {
      expect(ManhuakuClient.parseSourceLines('not json'), isEmpty);
      expect(ManhuakuClient.parseSourceLines('{"code":0}'), isEmpty);
    });

    test('内置线路是 4 条且 us2 默认', () {
      expect(ManhuakuClient.fallbackSourceLines.map((l) => l.url), [
        'https://us2.manhuaku.com.cn',
        'https://image1.manhuaku.com.cn',
        'https://us1.manhuaku.com.cn',
        'https://image3.manhuaku.com.cn',
      ]);
      expect(ManhuakuClient.fallbackSourceLines.first.isDefault, isTrue);
    });
  });
}
