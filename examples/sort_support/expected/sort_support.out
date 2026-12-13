CREATE EXTENSION sort_support;
CREATE TEMP TABLE numbers (n integer);
INSERT INTO numbers VALUES (0), (-2147483648), (2147483647), (1);
CREATE UNIQUE INDEX numbers_idx ON numbers (n reverse_int4_ops);
SET enable_seqscan = off;
DO $$
BEGIN
    IF NOT reverse_int4_used() THEN
        RAISE EXCEPTION 'sort support comparator was not called';
    END IF;
    IF (SELECT count(*) FROM numbers WHERE n > 0) <> 2 THEN
        RAISE EXCEPTION 'wrong index range';
    END IF;
    IF reverse_int4_cmp(2147483647, -2147483648) <> -1 THEN
        RAISE EXCEPTION 'wrong comparison';
    END IF;
    BEGIN
        INSERT INTO numbers VALUES (1);
        RAISE EXCEPTION 'duplicate accepted';
    EXCEPTION WHEN unique_violation THEN
        NULL;
    END;
END;
$$;
DROP TABLE numbers;
DROP EXTENSION sort_support;
