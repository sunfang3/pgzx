CREATE FUNCTION reverse_int4_cmp(integer, integer) RETURNS integer
AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;

CREATE FUNCTION reverse_int4_sort(internal) RETURNS void
AS 'MODULE_PATHNAME' LANGUAGE C STRICT;

CREATE OPERATOR CLASS reverse_int4_ops FOR TYPE integer USING btree AS
    OPERATOR 1 >,
    OPERATOR 2 >=,
    OPERATOR 3 =,
    OPERATOR 4 <=,
    OPERATOR 5 <,
    FUNCTION 1 reverse_int4_cmp(integer, integer),
    FUNCTION 2 reverse_int4_sort(internal);

CREATE FUNCTION reverse_int4_used() RETURNS boolean
AS 'MODULE_PATHNAME' LANGUAGE C VOLATILE;
