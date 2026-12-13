# pg_simple · PostgreSQL 中文与拼音全文检索

用 Zig 和 pgzx 移植 [wangfenjin/simple](https://github.com/wangfenjin/simple)
的核心分词和拼音切分算法。一个 GIN 索引可以同时查汉字、全拼、首字母、
英文和数字。词典内嵌，运行时不依赖 SQLite、外部分词服务或词典目录。

## 编译与安装

使用 Zig 0.17.1 和 UTF8 数据库。安装目标 PostgreSQL 的服务器开发头文件和
libpq 开发包。以下命令适用于 Debian / Ubuntu 上的 PostgreSQL 18，
也可将路径中的版本替换成 16 或 17。在仓库根目录执行：

```sh
cd extensions/pg_simple
export PG_CONFIG=/usr/lib/postgresql/18/bin/pg_config
zig build -Doptimize=safe -Dcpu=baseline -Dpg-install-root=/usr -p ./stage
```

按[部署指南](../../guide/deployment.md)把 `stage/` 中的文件按相对路径安装到
`/usr/` 下。使用独立 PostgreSQL 前缀时，选择匹配的 `PG_CONFIG`，
将 `-Dpg-install-root` 和 `-p` 都设为该前缀。在目标数据库中执行：

```sql
CREATE EXTENSION pg_simple;

CREATE TABLE articles (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title text NOT NULL,
    doc tsvector GENERATED ALWAYS AS (simple_vector(title)) STORED
);
CREATE INDEX articles_doc_gin ON articles USING gin (doc);

INSERT INTO articles(title) VALUES
    ('重庆火锅'), ('重庆大学'), ('周杰伦 Jay Chou 2025'), ('西安'), ('先');

SELECT id, simple_highlight(title, 'cq') AS title
FROM articles WHERE doc @@ simple_query('cq') ORDER BY id;
-- 1  [重庆]火锅
-- 2  [重庆]大学

SELECT title FROM articles WHERE doc @@ simple_query('ZJL ja 202');
-- 周杰伦 Jay Chou 2025

SELECT title FROM articles WHERE doc @@ simple_query('xian') ORDER BY id;
-- 西安
-- 先
```

生成列随写入自动更新。可以用 `ts_rank_cd(doc, simple_query($1))` 排序。
高亮会重新分词，建议先用索引过滤、排序和分页，再对返回的行生成摘要。

## 函数

所有函数都声明为 `IMMUTABLE STRICT PARALLEL SAFE`，任一实参为 NULL 时返回
NULL。下表中 `pinyin` 默认为 true，开关应在写入、查询和展示时保持一致。

| 调用 | 返回 | 语义 |
| --- | --- | --- |
| `simple_vector(text, pinyin)` | tsvector | 文档词位和同位读音，关闭拼音时只保留原词 |
| `simple_query(text, pinyin)` | tsquery | 组合检索条件，关闭拼音时跳过字母串的拼音拆分 |
| `simple_highlight(text, keywords, open_tag, close_tag, pinyin)` | text | 合并相邻命中，标记默认用方括号 |
| `simple_highlight_pos(text, keywords, pinyin)` | jsonb | 从 0 开始的 UTF-8 字节区间，含起点、不含终点 |
| `simple_snippet(text, keywords, max_tokens, open_tag, close_tag, pinyin)` | text | 选中命中词位最多的窗口，并列取最早，默认 24 个词位 |

```sql
SELECT simple_highlight('中华人民共和国国歌', '中华国歌');
-- [中华]人民共和[国国歌]
SELECT simple_highlight_pos('🙂重庆 + 重庆', 'chongq');
-- [[4, 10], [13, 19]]
SELECT simple_snippet('欢迎访问重庆大学官网', 'cqdx', 4);
-- …[重庆大学]…
```

高亮原样保留输入和标记。网页展示时请按字节区间拆分文本，分别转义，
避免把未经处理的用户内容当作 HTML。

## 匹配规则

- 连续英文字母转小写，数字单独成组。ASCII 空白和控制字符跳过。
  其他 Unicode 码位和标点各占一个词位。查询中的引号、冒号和运算符按字面量处理。
- 汉字、去声调读音及各读音的首字母共享位置。例如“重”同时索引
  `chong`、`zhong` 等词和首字母。多音字不按上下文消歧，因此召回可能偏宽。
- 查询中的各组用 AND 连接。“重庆”也可命中“重逢庆典”。
  要求汉字相邻时可写 `simple_query('重') <-> simple_query('庆')`。
- 英文和数字支持前缀匹配。2 到 20 个字母的查询还会尝试首字母串和
  合法拼音切分。每个拆分内部要求位置连续，最后一段允许前缀匹配。
  例如 `cq` 生成 `'cq':* | 'c' <-> 'q':*`。长于 20 个字母时只查原串前缀。
- 默认词典的 ü 归一为 u。可选的 cppjieba 分词和运行时加载自定义词典
  不在本版范围内。变更内嵌词典后需重新计算已有生成列，并重建表达式索引。

## 限制与测试

每篇文档最多 16,383 个词位，单词最多 2,046 字节。查询最多 128 组，
每组最多 128 个候选，展开后最多 1,024 个词项。拼音歧义过多时可加空格
拆成多组。PostgreSQL 自身也限制向量大小和单词可保存的位置数。
重复词非常多的长文建议分段建索引，避免丢失位置影响短语检索。
高亮使用原文的完整词位。

从仓库根目录执行 `ruby ci/postgres.rb 18` 可在独立集群运行
[回归测试](sql/pg_simple.sql)，包括 GIN 执行计划、更新后查询、多音字、
全拼、首字母、混合查询、标点转义和 UTF-8 偏移量。

内嵌数据来自 simple 随附的 pinyin-data 0.15.0，共 44,435 个码位。
来源、固定提交和 MIT 授权见 [NOTICE](NOTICE)。在本目录执行
`ruby tools/dictionary.rb /path/to/simple` 可从该提交再生成字典和音节表。
常规编译直接使用仓库中的数据。
