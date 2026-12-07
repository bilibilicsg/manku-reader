import 'dart:convert';
import 'dart:io';

import 'package:mhk_source/mhk_source.dart';
import 'package:test/test.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

SourceRule loadRule() {
  final text = File('../../docs/examples/manhuaku.json').readAsStringSync();
  return SourceRule.parse(jsonDecode(text) as Map<String, dynamic>);
}

void main() {
  late SourceRule rule;

  setUpAll(() => rule = loadRule());

  test('示例源 JSON 能被解析且基础字段正确', () {
    expect(rule.id, 'manhuaku');
    expect(rule.name, '漫库');
    expect(rule.homeUrl, 'https://www.manhuaku.com.cn/');
    expect(rule.search.item, 'a.book');
    expect(rule.pages.usesSelector, isFalse);
  });

  test('搜索页解析出 3 条作品并忽略非作品卡片', () {
    final results = JsonRuleSource.parseSearch(
      fixture('search.html'),
      rule,
      pageUrl: 'https://www.manhuaku.com.cn/search?query=%E6%B5%B7%E8%B4%BC&page=1',
    );
    expect(results.map((e) => e.id), ['907', '1064', '3436']);
    expect(results.first.title, '海贼王');
    expect(results.first.latest, '第1200话');
    expect(
      results.first.cover,
      'https://us2.manhuaku.com.cn/mh/9f4c0c8f0f5a4a2e8f4b6c2d1a3e5f70/cover.webp',
    );
    expect(results[1].title, '與游戲中心的少女異文化交流的故事');
  });

  test('详情页解析标题/状态/作者/简介/封面/最新章节', () {
    final detail = JsonRuleSource.parseDetail(
      fixture('detail.html'),
      rule,
      pageUrl: 'https://www.manhuaku.com.cn/comic/1064.html',
      comicId: '1064',
    );
    expect(detail.title, '與游戲中心的少女異文化交流的故事');
    expect(detail.status, '已完结');
    expect(detail.author, '安原宏和');
    expect(detail.description, '在游戲中心碰到了一位異國女孩子 結果因為文化不同而產生誤解的故事');
    expect(
      detail.cover,
      'https://us2.manhuaku.com.cn/mh/d5e77c797a5b4ee79394f53ecb927907/cover.webp',
    );
    final latest = JsonRuleSource.parseLatestChapter(
      fixture('detail.html'),
      rule.detail,
      pageUrl: 'https://www.manhuaku.com.cn/comic/1064.html',
    );
    expect(latest, '/chapter/1064-215596.html');
  });

  test('章节目录：按作品过滤、去重、保留文档顺序', () {
    final chapters = JsonRuleSource.parseChapters(
      fixture('chapter.html'),
      rule.detail.chapters,
      pageUrl: 'https://www.manhuaku.com.cn/chapter/1064-215596.html',
      comicId: '1064',
    );
    expect(
      chapters.map((e) => e.id),
      ['87413', '87414', '87415', '87416', '181437', '215596'],
    );
    expect(chapters.first.name, '第01话');
    expect(chapters[3].name, '正式连载');
    expect(chapters.map((e) => e.index), [1, 2, 3, 4, 5, 6]);
  });

  test('章节标题页拼接出全部图片地址', () {
    final pages = JsonRuleSource.parsePages(
      fixture('chapter.html'),
      rule.pages,
      pageUrl: 'https://www.manhuaku.com.cn/chapter/1064-215596.html',
    );
    expect(pages.total, 11);
    expect(
      pages.baseUrl,
      'https://us2.manhuaku.com.cn/mh/d5e77c797a5b4ee79394f53ecb927907/'
      '6f76d94d-21f9-477e-ba18-4f7379759c90',
    );
    expect(pages.images, hasLength(11));
    expect(
      pages.images.first,
      'https://us2.manhuaku.com.cn/mh/d5e77c797a5b4ee79394f53ecb927907/'
      '6f76d94d-21f9-477e-ba18-4f7379759c90/1.webp',
    );
    expect(pages.images.last, endsWith('/11.webp'));
  });

  test('选择器方案（item/urlField）解析图片列表', () {
    final selectorRule = SourceRule.parse({
      'schema': 1,
      'id': 'demo',
      'name': 'demo',
      'homeUrl': 'https://example.com/',
      'search': {'url': '/s?q={{key}}', 'item': 'a'},
      'detail': {'url': '/c/{{id}}.html'},
      'pages': {
        'url': '/p/{{chapterId}}.html',
        'item': 'img.chapter-image',
        'urlField': '@data-src',
      },
    });
    final pages = JsonRuleSource.parsePages(
      fixture('chapter_datasrc.html'),
      selectorRule.pages,
      pageUrl: 'https://example.com/p/1.html',
    );
    expect(pages.total, 3);
    expect(pages.images.first, 'https://us2.manhuaku.com.cn/mh/hash/uuid/1.webp');
    expect(pages.images.last, endsWith('/uuid/3.webp'));
  });

  test('RuleSelectors 支持 @attr 与 @attr#regex 形式', () {
    final plain = RuleSelectors.parse('@data-src');
    expect(plain.item, isNull);
    expect(plain.attr, 'data-src');
    expect(plain.regex, isNull);

    final withRegex = RuleSelectors.parse("@background-image#url\\('([^']+)'\\)");
    expect(withRegex.item, isNull);
    expect(withRegex.attr, 'background-image');
    expect(withRegex.regex, "url\\('([^']+)'\\)");

    // 普通选择器不受影响：CSS 里的 #id 不会被当成正则后缀。
    final selector = RuleSelectors.parse('#comicPages');
    expect(selector.item, '#comicPages');
    expect(selector.regex, isNull);
  });

  test('缺失规则字段时抛出可读错误', () {
    expect(
      () => SourceRule.parse({
        'schema': 1,
        'id': 'x',
        'name': 'x',
        'search': {'url': '/s?q={{key}}', 'item': 'a'},
        'detail': {'url': '/c/{{id}}.html'},
        'pages': {'url': '/p/{{chapterId}}.html'},
      }),
      throwsA(isA<SourceRuleException>()),
    );
    expect(
      () => SourceRule.parse({
        'schema': 2,
        'id': 'x',
        'name': 'x',
        'search': {'url': '/s', 'item': 'a'},
        'detail': {'url': '/c'},
        'pages': {'url': '/p'},
      }),
      throwsA(isA<SourceRuleException>()),
    );
  });
}
