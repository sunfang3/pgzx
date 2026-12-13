CREATE EXTENSION pg_simple;
\pset format unaligned
\pset tuples_only on
SELECT simple_vector('重 A12');
SELECT simple_query('cq');
SELECT simple_highlight('中华人民共和国国歌', '中华国歌');
SELECT simple_highlight('音乐银行', 'yinyue 银行', '<b>', '</b>');
SELECT simple_highlight_pos('🙂重庆 + 重庆', 'chongq');
SELECT simple_snippet('欢迎访问重庆大学官网', 'cqdx', 4);

CREATE TEMP TABLE items (
    id integer PRIMARY KEY, title text,
    doc tsvector GENERATED ALWAYS AS (simple_vector(title)) STORED
);
INSERT INTO items VALUES
    (1, '重庆火锅'), (2, '重阳节'), (3, '周杰伦 Jay Chou 2025'),
    (4, 'Chongqing'), (5, '音樂銀行'), (6, '重 庆'),
    (7, '重逢庆典'), (8, '西安'), (9, '先');
CREATE INDEX items_fts ON items USING gin(doc);
SET enable_seqscan = off;
SELECT array_agg(id ORDER BY id) FROM items WHERE doc @@ simple_query('chongqing');
SELECT array_agg(id ORDER BY id) FROM items WHERE doc @@ simple_query('ZQ');
SELECT array_agg(id ORDER BY id) FROM items WHERE doc @@ simple_query('重庆');
SELECT array_agg(id ORDER BY id) FROM items WHERE doc @@ simple_query('ZJL ja 202');
SELECT array_agg(id ORDER BY id) FROM items WHERE doc @@ simple_query('xian');
SELECT array_agg(id ORDER BY id) FROM items WHERE doc @@ simple_query('yinyue');
UPDATE items SET title = '北京' WHERE id = 1;
SELECT array_agg(id ORDER BY id) FROM items WHERE doc @@ simple_query('cq');

DO $test$
DECLARE
    t text;
    plan json;
BEGIN
    EXECUTE $q$EXPLAIN (FORMAT JSON) SELECT id FROM items WHERE doc @@ simple_query('chongqing')$q$ INTO plan;
    IF position('items_fts' in plan::text) = 0 THEN
        RAISE EXCEPTION 'expected GIN index scan';
    END IF;
    FOREACH t IN ARRAY ARRAY['&', '|', '!', '(', ')', ':', '*', '''', E'\\', '"', '🙂', '𠀀'] LOOP
        IF NOT simple_vector(t) @@ simple_query(t) OR simple_vector('a') @@ simple_query(t) THEN
            RAISE EXCEPTION 'literal mismatch for %', t;
        END IF;
    END LOOP;
    IF NOT simple_vector('周杰伦 123') @@ simple_query(' zhou杰伦 12 ')
       OR NOT simple_vector('张良宇') @@ simple_query('zhangliangy')
       OR NOT simple_vector('女') @@ simple_query('nu')
       OR simple_vector('重庆', false) @@ simple_query('cq')
       OR simple_vector('重庆') @@ simple_query('cq', false)
       OR simple_vector('重') @@ simple_query('chzh')
       OR simple_vector(NULL) IS NOT NULL OR simple_query(NULL) IS NOT NULL
       OR simple_vector('   ') <> ''::tsvector
       OR simple_highlight('北京', '北 京 上海') <> '北京'
       OR simple_highlight('周 杰伦', 'zjl') <> '[周] [杰伦]'
       OR simple_highlight_pos('北京', 'zz') <> '[]'::jsonb THEN
        RAISE EXCEPTION 'edge case failed';
    END IF;
END;
$test$;
SELECT simple_snippet('北京', '京', 0);
SELECT simple_query(repeat('安', 129));
SELECT simple_vector(repeat('a', 2047));
SELECT simple_query(repeat('an', 10));
DROP TABLE items;
DROP EXTENSION pg_simple;
