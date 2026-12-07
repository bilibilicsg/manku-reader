import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:test/test.dart';

String fixture(String name) => File('test/fixtures/features/$name').readAsStringSync();

const Map<String, String> _utf8Html = {'content-type': 'text/html; charset=utf-8'};
const Map<String, String> _utf8Json = {
  'content-type': 'application/json; charset=utf-8',
};

void main() {
  late String homeHtml;
  late String catsHtml;
  late String filteredHtml;
  late String rankingsHtml;
  late String newsHtml;
  late String newsDetailHtml;

  setUpAll(() {
    homeHtml = fixture('home.html');
    catsHtml = fixture('cats.html');
    filteredHtml = fixture('categories_filtered.html');
    rankingsHtml = fixture('rankings.html');
    newsHtml = fixture('news.html');
    newsDetailHtml = fixture('news_detail.html');
  });

  group('categories', () {
    test('解析 a.book 卡片：id/标题/封面/最新章节', () {
      final cards = ManhuakuClient.parseBookCards(filteredHtml);
      expect(cards, hasLength(24));
      expect(cards.first.id, '520');
      expect(cards.first.title, '高武：天才只是见我的门槛！');
      expect(cards.first.latest, '第47话');
      expect(cards.first.cover,
          'https://us2.manhuaku.com.cn/mh/f25fb2484f254a9597189d4b464f39fb/cover.webp');
      // comic id 也可能是非数字 slug。
      final jueShi = cards.firstWhere((card) => card.id == 'jue_shi_wu_shen');
      expect(jueShi.title, '绝世武神');
      expect(jueShi.latest, '弑皇同盟与守望者（1）');
    });

    test('分类页请求带筛选参数', () async {
      final requests = <http.Request>[];
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(filteredHtml, 200, headers: _utf8Html);
        }),
      );

      final cards = await client.categories(const ComicFilter(
        category: 1,
        tag: 15,
        status: 1,
        page: 2,
      ));

      expect(requests.single.method, 'GET');
      expect(requests.single.url.path, '/categories');
      expect(requests.single.url.queryParameters, {
        'category': '1',
        'tag': '15',
        'status': '1',
        'page': '2',
      });
      expect(cards, hasLength(24));
    });

    test('无筛选条件时不带 query', () async {
      final requests = <http.Request>[];
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(filteredHtml, 200, headers: _utf8Html);
        }),
      );

      await client.categories(const ComicFilter());
      expect(requests.single.url.hasQuery, isFalse);
    });

    test('updates 与分类共用 a.book 解析', () async {
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/updates');
          return http.Response(filteredHtml, 200, headers: _utf8Html);
        }),
      );
      expect(await client.updates(), hasLength(24));
    });
  });

  group('categoryTags', () {
    test('解析全部 tag 链接并去重', () {
      final tags = ManhuakuClient.parseCategoryTags(filteredHtml);
      expect(tags.first.id, 1);
      expect(tags.first.name, '节操');
      expect(tags.map((tag) => tag.id), containsAll([15, 42, 47, 78]));
      expect(tags.map((tag) => tag.id).toSet(), hasLength(tags.length));
      expect(tags.firstWhere((tag) => tag.id == 15).name, '热血');
    });

    test('cats.html 的 tag 链接也能解析', () {
      final tags = ManhuakuClient.parseCategoryTags(catsHtml);
      expect(tags.length, greaterThanOrEqualTo(70));
      expect(tags.map((tag) => tag.name), contains('热血'));
    });
  });

  group('ranking', () {
    test('解析 rank-card 网格并按 id 去重', () {
      final cards = ManhuakuClient.parseRanking(rankingsHtml);
      expect(cards, hasLength(30));
      expect(cards.first.id, '3407');
      expect(cards.first.title, '吸血鬼x吸血鬼');
      expect(cards.first.latest, '第03话');
      expect(cards.first.cover,
          'https://us2.manhuaku.com.cn/mh/fdca27b4c4604a23ad4d66f998eea6b8/cover.webp');
      expect(cards.map((card) => card.id).toSet(), hasLength(30));
      expect(cards.map((card) => card.id), containsAll(['3407', '3436', '907']));
    });

    test('regression：只有榜单行的页面退化为解析 rank-row/rising', () {
      const html = r'''
<section class="rising-board"><div class="rising-list">
  <a href="/comic/999.html"><i style="background-image:url('https://x/cover.webp')"></i>
  <span><strong>攀升作品</strong><em>第5话</em></span></a>
</div></section>
<section class="rank"><ol>
  <li><b>1</b><a href="/comic/1000.html">人气作品</a><span class="score">9</span></li>
</ol></section>
''';
      final cards = ManhuakuClient.parseRanking(html);
      expect(cards.map((card) => card.id), ['999', '1000']);
      expect(cards.first.title, '攀升作品');
      expect(cards.first.latest, '第5话');
      expect(cards.first.cover, 'https://x/cover.webp');
      expect(cards[1].title, '人气作品');
    });
  });

  group('homeSections', () {
    test('解析至少 3 个分区，跳过无卡片区块', () {
      final sections = ManhuakuClient.parseHomeSections(homeHtml);
      expect(sections.map((section) => section.title), [
        '今日热门漫画',
        '最新漫画更新',
        '精品漫画推荐',
        '热门漫画排行榜',
        '按漫画题材发现作品',
        '热门漫画专题与推荐',
      ]);
      expect(sections.map((section) => section.items.length), [6, 8, 6, 29, 21, 16]);
      expect(sections[0].subtitle, '发现近期受到读者关注的漫画作品');
    });

    test('热门卡片字段', () {
      final hot = ManhuakuClient.parseHomeSections(homeHtml).first;
      expect(hot.items.first.id, '3435');
      expect(hot.items.first.title, '口嗨撩撥女勇者們的大魔王，被抓後開啟強制新婚生活');
      expect(hot.items.first.latest, '第07话');
      expect(hot.items.first.cover,
          'https://us2.manhuaku.com.cn/mh/00c08dff3449426ab06289d2a275dbec/cover.webp');
      expect(hot.items.last.id, '903');
    });

    test('更新条目的最新章节取 .home-update-chapter', () {
      final latest = ManhuakuClient.parseHomeSections(homeHtml)[1];
      expect(latest.items.first.id, '520');
      expect(latest.items.first.latest, '第47话');
      expect(latest.items[1].id, '51');
      expect(latest.items[1].latest, '第12.3話');
    });

    test('隐藏 tab 面板不参与；排行榜条目取 em 分数', () {
      final sections = ManhuakuClient.parseHomeSections(homeHtml);
      final quality = sections[2];
      expect(quality.items.map((item) => item.id), isNot(contains('520')));
      expect(quality.items.first.id, '3407');
      expect(quality.items.first.latest, '第03话');

      final ranking = sections[3];
      expect(ranking.items.first.id, '3407');
      expect(ranking.items.first.latest, '2848');
    });

    test('题材/专题卡片只取作品链接，不把分区标题当作品名', () {
      final sections = ManhuakuClient.parseHomeSections(homeHtml);
      final genre = sections[4];
      expect(genre.items.first.id, '267');
      expect(genre.items.first.title, '欠债亿万，我被迫成为邪神打工人');
      expect(genre.items.first.latest, isEmpty);

      final topic = sections[5];
      expect(topic.items.first.id, '3435');
      expect(topic.items.first.title, '口嗨撩撥女勇者們的大魔王，被抓後開啟強制新婚生活');
    });
  });

  group('news', () {
    test('资讯列表：slug/标题/日期/封面/摘要', () {
      final items = ManhuakuClient.parseNewsList(newsHtml);
      expect(items, hasLength(8));
      expect(items.first.slug, '2026-11-01-week-news');
      expect(items.first.title, '2026-11-01本周漫画资讯');
      expect(items.first.date, '2026-11-02');
      expect(items.first.summary, '漫画资讯周报｜2026-10-26 ～ 2026-11-01');
      expect(items.first.cover, startsWith('https://moeapi.cc/'));
      expect(items.last.slug, '2026-09-05-news');
      expect(items.every((item) => item.slug.isNotEmpty && item.title.isNotEmpty),
          isTrue);
    });

    test('资讯详情：标题/日期/封面/正文段落/插图', () {
      final detail = ManhuakuClient.parseNewsDetail(
        newsDetailHtml,
        '2026-11-01-week-news',
      );
      expect(detail.slug, '2026-11-01-week-news');
      expect(detail.title, '2026-11-01本周漫画资讯');
      expect(detail.date, '2026-11-02 20:45');
      expect(detail.cover, startsWith('https://moeapi.cc/'));
      expect(detail.paragraphs, isNotEmpty);
      expect(detail.paragraphs.first, '由镰池和马原作、冬川基作画的：');
      expect(detail.paragraphs, contains('第1～2卷免费'));
      expect(detail.paragraphs, contains('《あしたのジョー》（明日之丈）'));
      expect(detail.paragraphs.every((text) => text.trim().isNotEmpty), isTrue);
      expect(detail.images, isEmpty);
    });

    test('newsDetail 请求 /news/<slug>.html', () async {
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/news/2026-11-01-week-news.html');
          return http.Response(newsDetailHtml, 200, headers: _utf8Html);
        }),
      );
      final detail = await client.newsDetail('2026-11-01-week-news');
      expect(detail.title, '2026-11-01本周漫画资讯');
    });
  });

  group('captcha', () {
    test('解析 {id,text} 并能解出答案', () {
      final captcha = ManhuakuClient.parseCaptcha('{"id":"cap-1","text":"14 - 13"}');
      expect(captcha.id, 'cap-1');
      expect(captcha.text, '14 - 13');
      expect(captcha.solve(), 1);
    });

    test('非法响应抛 ManhuakuException', () {
      expect(() => ManhuakuClient.parseCaptcha('not-json'),
          throwsA(isA<ManhuakuException>()));
      expect(() => ManhuakuClient.parseCaptcha('{"id":"only-id"}'),
          throwsA(isA<ManhuakuException>()));
    });

    test('GET /captcha', () async {
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/captcha');
          return http.Response('{"id":"cap-2","text":"7 + 5"}', 200,
              headers: _utf8Json);
        }),
      );
      final captcha = await client.captcha();
      expect(captcha.solve(), 12);
    });
  });

  group('login', () {
    test('POST JSON，解析 Set-Cookie 为 k=v; k2=v2', () async {
      final requests = <http.Request>[];
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(
            '{"success":true,"message":"登录成功","captchaRequired":false}',
            200,
            headers: {
              ..._utf8Json,
              'set-cookie':
                  'session=abc123; Path=/; HttpOnly, uid=42; Path=/',
            },
          );
        }),
      );

      final result = await client.login(
        email: 'a@b.c',
        password: 'secret',
        captchaId: 'cap-9',
        captcha: '3',
      );

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/login');
      expect(requests.single.headers['Content-Type'], contains('application/json'));
      final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(body['email'], 'a@b.c');
      expect(body['password'], 'secret');
      expect(body['rememberMe'], isTrue);
      expect(body['captchaId'], 'cap-9');
      expect(body['captcha'], '3');
      expect(result.success, isTrue);
      expect(result.message, '登录成功');
      expect(result.cookies, 'session=abc123; uid=42');
    });

    test('4xx 时透传服务端 message 与状态码', () async {
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          return http.Response(
            '{"success":false,"message":"验证码错误","captchaRequired":true}',
            400,
            headers: _utf8Json,
          );
        }),
      );

      await expectLater(
        client.login(
          email: 'a@b.c',
          password: 'secret',
          captchaId: 'cap-9',
          captcha: '0',
        ),
        throwsA(isA<ManhuakuException>()
            .having((error) => error.message, 'message', '验证码错误')
            .having((error) => error.statusCode, 'statusCode', 400)),
      );
    });

    test('200 但 success=false 时保留 message', () {
      final result = ManhuakuClient.parseLoginResult(
        '{"success":false,"message":"","captchaRequired":true}',
      );
      expect(result.success, isFalse);
      expect(result.message, '需要验证码');
    });
  });

  group('register', () {
    test('成功：POST /register 且 body 契约正确', () async {
      final requests = <http.Request>[];
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response('{"success":true}', 200, headers: _utf8Json);
        }),
      );

      final result = await client.register(
        nickname: 'manku',
        email: 'a@b.com',
        password: '123456',
      );

      expect(result.success, isTrue);
      expect(result.message, '注册成功，请登录');
      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/register');
      expect(
        requests.single.headers['Content-Type'],
        contains('application/json'),
      );
      final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(body['nickname'], 'manku');
      expect(body['email'], 'a@b.com');
      expect(body['password'], '123456');
      expect(body['confirmPwd'], '123456');
      expect(body['emailCode'], '');
    });

    test('服务端 success=false 时透传 message', () async {
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          return http.Response(
            '{"success":false,"message":"邮箱已被注册"}',
            200,
            headers: _utf8Json,
          );
        }),
      );

      final result = await client.register(
        nickname: 'manku',
        email: 'a@b.com',
        password: '123456',
      );
      expect(result.success, isFalse);
      expect(result.message, '邮箱已被注册');
    });

    test('本地校验邮箱与密码长度，不发请求', () async {
      var requests = 0;
      final client = ManhuakuClient(
        httpClient: MockClient((request) async {
          requests++;
          return http.Response('{"success":true}', 200, headers: _utf8Json);
        }),
      );

      final badEmail = await client.register(
        nickname: 'manku',
        email: 'not-an-email',
        password: '123456',
      );
      expect(badEmail.success, isFalse);
      expect(badEmail.message, '邮箱格式不正确');

      final shortPassword = await client.register(
        nickname: 'manku',
        email: 'a@b.com',
        password: '123',
      );
      expect(shortPassword.success, isFalse);
      expect(shortPassword.message, '密码至少 6 位');
      expect(requests, 0);
    });
  });

  group('parseSetCookieHeader', () {
    test('多段 Set-Cookie 与属性', () {
      expect(
        ManhuakuClient.parseSetCookieHeader(
          'a=1; Path=/; Expires=Wed, 09 Jun 2027 10:18:14 GMT, b=2; HttpOnly',
        ),
        'a=1; b=2',
      );
      expect(ManhuakuClient.parseSetCookieHeader(null), isEmpty);
      expect(ManhuakuClient.parseSetCookieHeader('   '), isEmpty);
    });
  });
}
