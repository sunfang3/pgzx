CREATE FUNCTION pg_temp.panic_probe(integer) RETURNS integer
AS '$libdir/pgzx_unit', 'panic_probe' LANGUAGE C STRICT VOLATILE;

SELECT pg_backend_pid() AS original_pid \gset
CREATE TEMP TABLE changes (n integer);

-- A real bounds violation must abort the statement and transaction.
BEGIN;
INSERT INTO changes VALUES (1);
\set ON_ERROR_STOP off
SELECT pg_temp.panic_probe(2);
\set failure :SQLSTATE
SELECT 1;
\set aborted :SQLSTATE
\set ON_ERROR_STOP on
ROLLBACK;

-- Division by zero makes any failed assertion fatal to psql.
SELECT 1 / (:'failure' = 'XX000' AND :'aborted' = '25P02'
            AND pg_backend_pid() = :original_pid
            AND NOT EXISTS (SELECT FROM changes)
            AND pg_temp.panic_probe(1) IS NOT DISTINCT FROM 42)::int AS backend_survived;

-- Check subtransaction rollback, both kinds of panic and repeated use.
DO $$
DECLARE
    i integer;
BEGIN
    FOREACH i IN ARRAY ARRAY[-1, 2, -2, -3, -1, 2] LOOP
        BEGIN
            INSERT INTO changes VALUES (i);
            PERFORM pg_temp.panic_probe(i);
            RAISE EXCEPTION 'expected panic';
        EXCEPTION WHEN SQLSTATE 'XX000' THEN
            IF SQLERRM <> 'Zig panic in PostgreSQL extension' THEN
                RAISE;
            END IF;
        END;
        IF EXISTS (SELECT FROM changes) OR pg_temp.panic_probe(0) IS DISTINCT FROM 41 THEN
            RAISE EXCEPTION 'failed to recover';
        END IF;
    END LOOP;
END;
$$;
