import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:test/test.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

const Map<String, String> _utf8Html = {'content-type': 'text/html; charset=utf-8'};
const Map<String, String> _utf8Json = {
  'content-type': 'application/json; charset=utf-8',
};

void main() {
  late String searchHtml;
  late String detailHtml;
  late String chapterHtml;

  setUpAll(() {
    searchHtml = fixture('search.html');
    detailHtml = fixture('detail.html');
    chapterHtml = fixture('chapter.html');
  });

  test('search：拼 URL、URL 编码、解析结果', () async {
    final requests = <http.Request>[];
    final client = ManhuakuClient(
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(searchHtml, 200, headers: _utf8Html);
      }),
    );

    final results = await client.search('海贼 王', page: 2);

    expect(requests, hasLength(1));
    expect(requests.single.url.path, '/search');
    expect(requests.single.url.queryParameters['query'], '海贼 王');
    expect(requests.single.url.queryParameters['page'], '2');
    expect(requests.single.headers['User-Agent'],
        contains('Mobile Safari'));
    expect(results.map((r) => r.id), ['907', '1064', '3436']);
  });

  test('comic：详情页 → 最新章节页抽屉拿全量章节', () async {
    final paths = <String>[];
    final client = ManhuakuClient(
      httpClient: MockClient((request) async {
        paths.add(request.url.path);
        return switch (request.url.path) {
          '/comic/1064.html' =>
            http.Response(detailHtml, 200, headers: _utf8Html),
          '/chapter/1064-215596.html' =>
            http.Response(chapterHtml, 200, headers: _utf8Html),
          _ => http.Response('not found', 404),
        };
      }),
    );

    final detail = await client.comic('1064');

    expect(paths, ['/comic/1064.html', '/chapter/1064-215596.html']);
    expect(detail.title, '與游戲中心的少女異文化交流的故事');
    expect(detail.chapters, hasLength(6));
    expect(detail.chapters.first.id, '87413');
    expect(detail.chapters.last.id, '215596');
    expect(detail.chapters.last.index, 6);
  });

  test('pages：请求章节页并拼图片 URL', () async {
    final client = ManhuakuClient(
      httpClient: MockClient((request) async {
        expect(request.url.path, '/chapter/1064-215596.html');
        return http.Response(chapterHtml, 200, headers: _utf8Html);
      }),
    );

    final pages = await client.pages('1064', '215596');
    expect(pages.total, 11);
    expect(pages.images.first, endsWith('/1.webp'));
    expect(pages.images.last, endsWith('/11.webp'));
  });

  test('非 200 抛 ManhuakuException 并带 statusCode', () async {
    final client = ManhuakuClient(
      httpClient: MockClient(
        (request) async => http.Response('gone', 404),
      ),
    );

    await expectLater(
      client.search('海贼王'),
      throwsA(isA<ManhuakuException>()
          .having((e) => e.statusCode, 'statusCode', 404)),
    );
  });

  test('网络失败重试后成功（共 3 次尝试）', () async {
    var calls = 0;
    final client = ManhuakuClient(
      httpClient: MockClient((request) async {
        calls++;
        if (calls < 3) return http.Response('busy', 500);
        return http.Response(searchHtml, 200, headers: _utf8Html);
      }),
    );

    final results = await client.search('海贼王');
    expect(calls, 3);
    expect(results, hasLength(3));
  });

  test('sourceLines 成功时解析接口数据', () async {
    const body = '''
{"code":0,"data":{"lines":[
  {"id":3,"url":"https://us2.manhuaku.com.cn","isDefault":true},
  {"id":1,"url":"https://image1.manhuaku.com.cn"}
]}}
''';
    final client = ManhuakuClient(
      httpClient: MockClient((request) async {
        expect(request.url.path, '/api/source-lines/1');
        return http.Response(body, 200, headers: _utf8Json);
      }),
    );

    final lines = await client.sourceLines();
    expect(lines.map((l) => l.id), [3, 1]);
    expect(lines.first.isDefault, isTrue);
  });

  test('sourceLines 失败时返回 4 条内置线路', () async {
    final client = ManhuakuClient(
      httpClient: MockClient(
        (request) async => http.Response(jsonEncode({'error': 'x'}), 404),
      ),
    );

    final lines = await client.sourceLines();
    expect(lines, hasLength(4));
    expect(lines.map((l) => l.url), [
      'https://us2.manhuaku.com.cn',
      'https://image1.manhuaku.com.cn',
      'https://us1.manhuaku.com.cn',
      'https://image3.manhuaku.com.cn',
    ]);
    expect(lines.first.url, 'https://us2.manhuaku.com.cn');
    expect(lines.last.url, 'https://image3.manhuaku.com.cn');
  });
}
