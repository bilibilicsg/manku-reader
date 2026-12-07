import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:test/test.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// 只用于注册表测试的最小数据源实现。
class _FakeSource implements ComicSource {
  _FakeSource(this.id);

  @override
  final String id;

  @override
  String get name => 'fake-$id';

  @override
  String get homeUrl => 'https://example.com/';

  @override
  bool get supportsAuth => false;

  @override
  Future<List<ComicSummary>> search(String keyword, {int page = 1}) async =>
      const <ComicSummary>[];

  @override
  Future<ComicDetail> comic(String comicId) => throw UnimplementedError();

  @override
  Future<ChapterPages> pages(String comicId, String chapterId) =>
      throw UnimplementedError();

  @override
  Future<List<SourceLine>> sourceLines() => throw UnimplementedError();
}

void main() {
  group('SourceRegistry', () {
    test('构造时默认注册漫画库', () {
      final registry = SourceRegistry();

      expect(registry.all.map((source) => source.id), ['manhuaku']);
      final manhuaku = registry.byId('manhuaku');
      expect(manhuaku.name, '漫画库');
      expect(manhuaku.homeUrl, 'https://www.manhuaku.com.cn/');
      expect(manhuaku.supportsAuth, isTrue);
      expect(registry.defaultSource.id, 'manhuaku');
    });

    test('register 后可 byId 取到，all 保持注册顺序', () {
      final registry = SourceRegistry();
      final other = _FakeSource('other');
      registry.register(other);

      expect(registry.byId('other'), same(other));
      expect(registry.all.map((source) => source.id), ['manhuaku', 'other']);
    });

    test('byId 查不到回退到 defaultSource', () {
      final registry = SourceRegistry();

      expect(registry.byId('missing'), same(registry.defaultSource));
      expect(registry.byId('missing').id, 'manhuaku');
    });

    test('重复 id 抛 ArgumentError', () {
      final registry = SourceRegistry();

      expect(
        () => registry.register(_FakeSource('manhuaku')),
        throwsArgumentError,
      );
    });

    test('不注册默认源且为空时 defaultSource 抛 StateError', () {
      final registry = SourceRegistry(registerDefaults: false);

      expect(registry.all, isEmpty);
      expect(() => registry.defaultSource, throwsStateError);
    });
  });

  group('ManhuakuSource', () {
    test('实现基础接口与可选能力接口', () {
      final source = ManhuakuSource();

      expect(source, isA<ComicSource>());
      expect(source, isA<FilterableSource>());
      expect(source, isA<HomeSource>());
      expect(source, isA<AuthSource>());
      expect(source.id, ManhuakuSource.defaultId);
      expect(source.name, '漫画库');
    });

    test('search 转发到 ManhuakuClient（MockClient 验证 URL）', () async {
      final requests = <http.Request>[];
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(
            fixture('search.html'),
            200,
            headers: const {'content-type': 'text/html; charset=utf-8'},
          );
        }),
      );
      final source = ManhuakuSource(client: client);

      final results = await source.search('海贼王', page: 2);

      expect(requests, hasLength(1));
      expect(requests.single.url.path, '/search');
      expect(requests.single.url.queryParameters, {
        'query': '海贼王',
        'page': '2',
      });
      expect(results.map((comic) => comic.id), ['907', '1064', '3436']);
    });
  });
}
