-- Row policies on tables with a blending engine require an explicit opt-in.

DROP TABLE IF EXISTS t_blending_src;
CREATE TABLE t_blending_src (x UInt32) ENGINE = MergeTree ORDER BY x;
CREATE TABLE t_blending_merge (x UInt32) ENGINE = Merge(currentDatabase(), '^t_blending_src$');
CREATE TABLE t_blending_buffer (x UInt32) ENGINE = Buffer(currentDatabase(), t_blending_src, 1, 100, 100, 100, 100, 1000000, 10000000);
CREATE TABLE t_blending_dist (x UInt32) ENGINE = Distributed(test_shard_localhost, currentDatabase(), t_blending_src);
CREATE VIEW t_blending_view AS SELECT * FROM t_blending_src;
CREATE MATERIALIZED VIEW t_blending_mv ENGINE = MergeTree ORDER BY x AS SELECT * FROM t_blending_src;

SET allow_suspicious_row_policies_with_blending_engines = 0;

-- A table which stores its own data is not affected.
CREATE ROW POLICY p_blending ON t_blending_src USING x < 3 TO ALL;
DROP ROW POLICY p_blending ON t_blending_src;

CREATE ROW POLICY p_blending ON t_blending_merge USING x < 3 TO ALL; -- { serverError BAD_ARGUMENTS }
CREATE ROW POLICY p_blending ON t_blending_buffer USING x < 3 TO ALL; -- { serverError BAD_ARGUMENTS }
CREATE ROW POLICY p_blending ON t_blending_dist USING x < 3 TO ALL; -- { serverError BAD_ARGUMENTS }
CREATE ROW POLICY p_blending ON t_blending_view USING x < 3 TO ALL; -- { serverError BAD_ARGUMENTS }
CREATE ROW POLICY p_blending ON t_blending_mv USING x < 3 TO ALL; -- { serverError BAD_ARGUMENTS }

-- A policy for a table which does not exist is not checked.
CREATE ROW POLICY p_blending ON t_blending_absent USING x < 3 TO ALL;
DROP ROW POLICY p_blending ON t_blending_absent;

SET allow_suspicious_row_policies_with_blending_engines = 1;

CREATE ROW POLICY p_blending ON t_blending_dist USING x < 3 TO ALL;
ALTER ROW POLICY p_blending ON t_blending_dist USING x < 4;

-- The check is applied to ALTER as well.
SET allow_suspicious_row_policies_with_blending_engines = 0;
ALTER ROW POLICY p_blending ON t_blending_dist USING x < 5; -- { serverError BAD_ARGUMENTS }

SELECT short_name, table, select_filter FROM system.row_policies WHERE database = currentDatabase() ORDER BY table;

-- DROP is not affected by the setting.
DROP ROW POLICY p_blending ON t_blending_dist;

DROP TABLE t_blending_mv;
DROP TABLE t_blending_view;
DROP TABLE t_blending_dist;
DROP TABLE t_blending_buffer;
DROP TABLE t_blending_merge;
DROP TABLE t_blending_src;
