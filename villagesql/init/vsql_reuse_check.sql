-- Run by vsql-loop.sh after every restart, or at the end of every step with
-- RECOVER=0 (CHECK_SQL). Lines starting with FAIL, and any error, are
-- findings; INFO lines go to the loop log.
--
-- For each table of init/vsql_reuse_init.sql: every secondary index has the
-- same rows as the clustered index, and every row's custom columns hold the
-- value in s. A KNN query over the whole table returns every row. After a
-- restart r3's index is empty, as vsql_knn_index_test keeps its entries in
-- memory only, so r3's KNN scan is checked only when the index has entries
-- (with RECOVER=0, at the end of a step).

DELETE FROM ru.bad;

CALL ru.p_idx_check('r1', 'k_g', 'g', 'id');
CALL ru.p_idx_check('r2', 'k_g', 'g', 'id');
CALL ru.p_idx_check('r2', 'k_s', 's', 'id');
CALL ru.p_idx_check('r3', 'k_g', 'g', 'id');
CALL ru.p_idx_check('r4', 'k_g', 'g', 'a,b');
CALL ru.p_idx_check('r5', 'k_g', 'g', 'id');

CALL ru.p_verify('r1');
CALL ru.p_verify('r2');
CALL ru.p_verify('r3');
CALL ru.p_verify('r4');
CALL ru.p_verify('r5');

SELECT CONCAT('FAIL ', t, ' ', k, IF(s IS NULL, '', CONCAT(': value differs from s = ', s)))
  FROM ru.bad LIMIT 10;

SELECT CONCAT('INFO ', COUNT(*), ' differences') FROM ru.bad HAVING COUNT(*) > 10;

-- The KNN scans return every row once: rows returned more or fewer times
-- than the table has them, by id.
SET @r3_knn = vsql_knn_index_test.kvec_entry_count() > 0;
SELECT 'INFO r3 KNN scan not checked: its index is empty after the restart'
  FROM DUAL WHERE NOT @r3_knn;
DROP TABLE IF EXISTS ru.knn;
CREATE TABLE ru.knn (t VARCHAR(8), id INT);
INSERT INTO ru.knn SELECT 'r3', id FROM (SELECT id FROM ru.r3
  ORDER BY vsql_knn_index_test.kvec_l2_distance(v, '[0,0,0,0]') LIMIT 1000) q;
DELETE FROM ru.knn WHERE t = 'r3' AND NOT @r3_knn;
INSERT INTO ru.knn SELECT 'r5', id FROM (SELECT id FROM ru.r5
  ORDER BY cube_distance(c, '(0,0)') LIMIT 1000) q;
SELECT CONCAT('FAIL ', x.t, ' KNN scan returns id ', x.id, ' ', x.k,
              ' times, table has it ', x.n, ' times')
  FROM (SELECT t, id, SUM(k) k, SUM(n) n FROM (
          SELECT t, id, 1 k, 0 n FROM ru.knn
          UNION ALL SELECT 'r3', id, 0, 1 FROM ru.r3 WHERE @r3_knn
          UNION ALL SELECT 'r5', id, 0, 1 FROM ru.r5) a
        GROUP BY t, id HAVING k <> n) x
  ORDER BY x.t, x.id LIMIT 10;

SELECT CONCAT('INFO rows r1..r5: ',
              (SELECT COUNT(*) FROM ru.r1), ' ', (SELECT COUNT(*) FROM ru.r2), ' ',
              (SELECT COUNT(*) FROM ru.r3), ' ', (SELECT COUNT(*) FROM ru.r4), ' ',
              (SELECT COUNT(*) FROM ru.r5));
