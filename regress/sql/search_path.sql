--
-- pg_repack connects with search_path = pg_catalog, pg_temp.
--
CREATE FUNCTION public.sp_rev_cmp(int4, int4) RETURNS int4 LANGUAGE sql IMMUTABLE STRICT
  AS 'SELECT pg_catalog.btint4cmp($2, $1)';
CREATE FUNCTION public.sp_twice(int4) RETURNS int4 LANGUAGE sql IMMUTABLE STRICT
  AS 'SELECT $1 * 2';
CREATE OPERATOR CLASS public.sp_rev_ops FOR TYPE int4 USING btree AS
    OPERATOR 1 >, OPERATOR 2 >=, OPERATOR 3 =, OPERATOR 4 <=, OPERATOR 5 <,
    FUNCTION 1 public.sp_rev_cmp(int4, int4);

CREATE TABLE sp_public (id int PRIMARY KEY, a int, b int);
INSERT INTO sp_public SELECT i, i, i FROM generate_series(1, 5) i;
CREATE INDEX sp_public_opclass_idx ON sp_public (a public.sp_rev_ops);
CREATE INDEX sp_public_expr_idx ON sp_public (public.sp_twice(b));

-- Parallel index build with objects from public
-- (each index build is logged twice: when started and when finished)
\! pg_repack --dbname=contrib_regression --table=sp_public --jobs=2 2>&1 | grep -cE 'USING btree \((a public.sp_rev_ops|public.sp_twice\(b\))\)'
\! pg_repack --dbname=contrib_regression --table=sp_public --jobs=2 2>&1 | grep -E '^(INFO: repacking table|WARNING|ERROR)'
SELECT indexdef FROM pg_indexes WHERE tablename = 'sp_public' ORDER BY indexname;

-- Unqualified names found in public
\! pg_repack --dbname=contrib_regression --parent-table=sp_public
\! pg_repack --dbname=contrib_regression --only-indexes --table=sp_public
\! pg_repack --dbname=contrib_regression --index=sp_public_opclass_idx

-- Unqualified name found through a custom search_path of the database
CREATE SCHEMA sp_other;
CREATE TABLE sp_other.sp_only (id int PRIMARY KEY, v int);
INSERT INTO sp_other.sp_only SELECT i, i FROM generate_series(1, 3) i;
ALTER DATABASE contrib_regression SET search_path = sp_other, public;

\! pg_repack --dbname=contrib_regression --table=sp_only

ALTER DATABASE contrib_regression RESET search_path;

-- Without the custom search_path the same name is not found
\! pg_repack --dbname=contrib_regression --table=sp_only

-- Cleanup
SET client_min_messages = warning;
DROP SCHEMA sp_other CASCADE;
DROP TABLE sp_public;
DROP OPERATOR CLASS public.sp_rev_ops USING btree;
DROP FUNCTION public.sp_twice(int4);
DROP FUNCTION public.sp_rev_cmp(int4, int4);
RESET client_min_messages;
