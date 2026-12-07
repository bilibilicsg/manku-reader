# 漫画源 JSON 格式（v1）

「漫库·纯阅读器」不内置任何站点，用户通过「导入源」添加。一个源就是一个 JSON 文件，
也可以在导入框里直接粘贴 JSON 文本。

## 顶层字段

| 字段 | 必填 | 说明 |
|---|---|---|
| `schema` | 是 | 固定 `1` |
| `id` | 是 | 唯一标识，小写字母/数字/下划线，如 `manhuaku` |
| `name` | 是 | 展示名，如「漫画库」 |
| `homeUrl` | 否 | 站点首页，用于下载图片时补 Referer |
| `headers` | 否 | 额外请求头（如 `User-Agent`），值为字符串 |
| `search` | 是 | 搜索规则 |
| `detail` | 是 | 详情与章节规则 |
| `pages` | 是 | 章节图片规则 |

## 选择器写法

`"h3"`、`".book .thumb"`、`"meta[property=og:image]"` 等 CSS 选择器，可加后缀：

- `@text`：取文本（默认）
- `@href` / `@content` / `@data-src`：取属性
- `#正则`：对取到的值再跑一次正则，取第 1 个捕获组，如
  `"{{href}}#/comic/(\\d+)\\.html"`。`{{href}}` 表示当前元素的 href。
- `@background-image#url\\('([^']+)'\\)`：取 style 里的 url()。

## URL 模板

`{{key}}`、`{{page}}`、`{{id}}`、`{{chapterId}}`、`{{base}}`、`{{index}}` 会被替换；
相对的 `url` 会拼到 `homeUrl` 后面。

## search

```json
"search": {
  "url": "/search?query={{key}}&page={{page}}",
  "item": "a.book",
  "id": "{{href}}#/comic/(\\d+)\\.html",
  "title": "h3",
  "cover": ".thumb@background-image#url\\('([^']+)'\\)",
  "latest": ".book-latest"
}
```

## detail

```json
"detail": {
  "url": "/comic/{{id}}.html",
  "title": "h1",
  "cover": "meta[property=og:image]@content",
  "status": ".profile-title span",
  "author": ".profile-meta p@text",
  "description": ".profile-desc",
  "latestChapter": ".profile-latest a@href",
  "chapters": {
    "url": "{{latestChapter}}",
    "item": ".drawer-list a",
    "id": "{{href}}#/chapter/\\d+-(\\d+)\\.html",
    "name": "@text"
  }
}
```

`chapters.url` 为空时直接解析 detail 页；`chapters.item` 为空时用 `detail` 页的
`a[href*=chapter]`。章节按文档顺序、id 去重，`index` 从 1 开始。

## pages

两种写法，二选一：

**A. 正则抽取（适合页面内嵌 JS 变量的站点）**

```json
"pages": {
  "url": "/chapter/{{id}}-{{chapterId}}.html",
  "totalRegex": "totalPages\\s*=\\s*parseInt\\('(\\d+)'\\)",
  "baseRegex": "imgBaseUrl\\s*=\\s*'([^']+)'",
  "imageUrl": "{{base}}{{index}}.webp"
}
```

**B. 选择器抽取**

```json
"pages": {
  "url": "/chapter/{{id}}-{{chapterId}}.html",
  "item": ".reader img",
  "urlField": "@src"
}
```

选择器取到的相对路径以章节页 URL 为基准解析。

## 导入与校验

- 导入时校验：`schema==1`、`id` 合法、`name` 非空、三段规则存在、模板里出现的
  `{{key}}` 只能是已知变量。
- 同一个 `id` 再次导入视为更新。
- 默认不带任何源；用户可以删除源，删除后书架/历史保留但打开时提示「源已删除」。
