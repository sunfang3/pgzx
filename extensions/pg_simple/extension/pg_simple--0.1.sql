CREATE FUNCTION simple_vector(document text, pinyin boolean DEFAULT true)
RETURNS tsvector AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT PARALLEL SAFE;

CREATE FUNCTION simple_query(keywords text, pinyin boolean DEFAULT true)
RETURNS tsquery AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT PARALLEL SAFE;

CREATE FUNCTION simple_highlight(document text, keywords text,
    open_tag text DEFAULT '[', close_tag text DEFAULT ']', pinyin boolean DEFAULT true)
RETURNS text AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT PARALLEL SAFE;

CREATE FUNCTION simple_highlight_pos(document text, keywords text, pinyin boolean DEFAULT true)
RETURNS jsonb AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT PARALLEL SAFE;

CREATE FUNCTION simple_snippet(document text, keywords text, max_tokens integer DEFAULT 24,
    open_tag text DEFAULT '[', close_tag text DEFAULT ']', pinyin boolean DEFAULT true)
RETURNS text AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT PARALLEL SAFE;
