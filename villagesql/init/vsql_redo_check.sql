-- Run by vsql-loop.sh after every restart, or at the end of every step with
-- RECOVER=0 (CHECK_SQL). Lines starting with FAIL, and any error, are
-- findings; INFO lines go to the loop log.
--
-- After a kill, recovery may still be rolling back a large transaction while
-- this runs: its rows must not be seen. For each batch of
-- init/vsql_redo_init.sql: the table has rd.batches.n rows of it, all in
-- version rd.batches.ver; every row's custom values are the ones s says; k_s
-- matches the clustered index; the R-tree index of b2 returns every row
-- once. vsql_knn_index_test keeps its index in memory only, so b1's KNN
-- index is empty after a restart and is not checked.

-- INSERT ... SELECT at READ COMMITTED reads without locking: the transaction
-- recovery rolls back still holds its row locks.
SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;

SELECT CONCAT('INFO transactions rolling back: ', COUNT(*), ', rows ',
              IFNULL(SUM(trx_rows_modified), 0))
  FROM information_schema.innodb_trx WHERE trx_state = 'ROLLING BACK';

DELETE FROM rd.bad;

-- Row count and version of every batch.
INSERT INTO rd.bad
  SELECT CONCAT('batch ', x.b, ': ', IFNULL(y.c, 0), ' rows in versions ',
                IFNULL(y.lo, '-'), '..', IFNULL(y.hi, '-'), ', rd.batches says ',
                x.n, ' rows in version ', x.ver)
    FROM rd.batches x
    LEFT JOIN (SELECT b, COUNT(*) c, MIN(ver) lo, MAX(ver) hi FROM rd.b1 GROUP BY b
               UNION ALL
               SELECT b, COUNT(*), MIN(ver), MAX(ver) FROM rd.b2 GROUP BY b) y
      ON y.b = x.b
   WHERE IFNULL(y.c, 0) <> x.n OR (x.n > 0 AND (y.lo <> x.ver OR y.hi <> x.ver));

-- Values.
INSERT INTO rd.bad
  SELECT CONCAT('b1 row ', b, ',', i, ' version ', ver, ': s ', s, ' n ',
                IFNULL(vsql_storage_test.STORED_INT::to_string(n), 'NULL'), ' v ',
                vsql_knn_index_test.KVECTOR::to_string(v))
    FROM rd.b1
   WHERE s <> rd.f_x(b, i, ver)
      OR NOT (vsql_storage_test.STORED_INT::to_string(n) <=> s)
      OR vsql_knn_index_test.KVECTOR::to_string(v) <>
         vsql_knn_index_test.KVECTOR::to_string(
           vsql_knn_index_test.KVECTOR::from_string(CONCAT('[', s, ',1,0,0]')))
   LIMIT 10;
INSERT INTO rd.bad
  SELECT CONCAT('b2 row ', b, ',', i, ' version ', ver, ': s ', s, ' n ',
                IFNULL(vsql_storage_test.STORED_INT::to_string(n), 'NULL'), ' c ',
                cube_to_string(b2.c))
    FROM rd.b2 LEFT JOIN rd.cvals cv ON cv.x = rd.f_x(b, i, ver)
   WHERE s <> rd.f_x(b, i, ver)
      OR NOT (vsql_storage_test.STORED_INT::to_string(n) <=> s)
      OR NOT (b2.c <=> cv.c)
   LIMIT 10;

CALL rd.p_idx_check('b1', 'k_s');
CALL rd.p_idx_check('b2', 'k_s');

-- The R-tree scan of b2 returns every row once.
DROP TABLE IF EXISTS rd.knn;
CREATE TABLE rd.knn (b INT, i INT);
INSERT INTO rd.knn SELECT b, i FROM (SELECT b, i FROM rd.b2
  ORDER BY cube_distance(c, '(0, 0)') LIMIT 1000000) q;
INSERT INTO rd.bad
  SELECT CONCAT('b2 R-tree scan returns row ', b, ',', i, ' ', SUM(k), ' times, table has it ',
                SUM(t), ' times')
    FROM (SELECT b, i, 1 k, 0 t FROM rd.knn UNION ALL SELECT b, i, 0, 1 FROM rd.b2) a
   GROUP BY b, i HAVING SUM(k) <> SUM(t)
   LIMIT 10;

SELECT CONCAT('FAIL ', what) FROM rd.bad LIMIT 20;
SELECT CONCAT('INFO ', COUNT(*), ' findings') FROM rd.bad HAVING COUNT(*) > 20;

SELECT CONCAT('INFO rows b1 ', (SELECT COUNT(*) FROM rd.b1), ' b2 ', (SELECT COUNT(*) FROM rd.b2),
              ', large batches ', GROUP_CONCAT(CONCAT(b, ':', n) ORDER BY b))
  FROM rd.batches WHERE b <= 4;
