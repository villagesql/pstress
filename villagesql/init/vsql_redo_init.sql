-- Run once per fresh datadir, before pstress step 1.
-- Rows are written in batches, one transaction per batch
-- (grammar/vsql_redo_dml.sql): a batch is rewritten, updated or deleted as a
-- whole, and rd.batches holds its row count and version in the same
-- transaction. After a crash each batch is therefore all there or all gone,
-- in the version rd.batches says (init/vsql_redo_check.sql).
--
-- Batches 1..4 are large (2000 to 20000 rows, BLOBs up to 16 KB): with the
-- 8 MB redo log of conf/vsql_redo.conf one such transaction needs the log
-- many times over. Batches 5..40 have up to 300 rows and fit in it.
-- Odd batches go to rd.b1 (column stores STORED_INT and KVECTOR, a KNN index
-- on v), even batches to rd.b2 (STORED_INT and an in-row cube with an R-tree
-- index).
--
-- Every row's custom values come from x = rd.f_x(b, i, ver), which is also in
-- s: n = x, v = '[x,1,0,0]', c = '(x, 1)'. A cube(2) value can only be
-- written from a literal or another cube(2), so c is copied from rd.cvals,
-- which holds '(x, 1)' for every x.

SET PERSIST vsql_allow_preview_extensions = ON;
INSTALL EXTENSION vsql_storage_test;
INSTALL EXTENSION vsql_knn_index_test;
INSTALL EXTENSION vsql_cube;

CREATE DATABASE rd;
USE rd;

CREATE TABLE batches (
  b INT PRIMARY KEY,
  n INT NOT NULL,
  ver INT NOT NULL
);

CREATE TABLE b1 (
  b INT NOT NULL,
  i INT NOT NULL,
  ver INT NOT NULL,
  s VARCHAR(16) NOT NULL,
  n STORED_INT,
  v KVECTOR NOT NULL,
  pad MEDIUMBLOB,
  PRIMARY KEY (b, i),
  KEY k_s (s),
  INDEX iv (v kvec_profile_l2_btree) USING EXTENDED(vsql_knn_index_test.kvec_l2_btree)
);

CREATE TABLE b2 (
  b INT NOT NULL,
  i INT NOT NULL,
  ver INT NOT NULL,
  s VARCHAR(16) NOT NULL,
  n STORED_INT,
  c `cube`(2) NOT NULL,
  pad MEDIUMBLOB,
  PRIMARY KEY (b, i),
  KEY k_s (s),
  INDEX ic (c) USING EXTENDED(vsql_cube.rtree)
);

-- Row numbers for INSERT ... SELECT.
CREATE TABLE seq (k INT PRIMARY KEY);
SET SESSION cte_max_recursion_depth = 20001;
INSERT INTO seq
  WITH RECURSIVE q (k) AS (SELECT 0 UNION ALL SELECT k + 1 FROM q WHERE k < 19999)
  SELECT k FROM q;

INSERT INTO batches
  WITH RECURSIVE q (b) AS (SELECT 1 UNION ALL SELECT b + 1 FROM q WHERE b < 40)
  SELECT b, 0, 0 FROM q;

CREATE TABLE cvals (x INT PRIMARY KEY, c `cube`(2) NOT NULL);

-- Findings of the checks.
CREATE TABLE bad (what VARCHAR(255));

DELIMITER //

CREATE FUNCTION rd.f_x(b INT, i INT, ver INT) RETURNS INT DETERMINISTIC
BEGIN
  RETURN (b * 7919 + i * 31 + ver * 101) MOD 99991;
END//

CREATE PROCEDURE rd.p_exec(q TEXT)
BEGIN
  SET @rd_q = q;
  PREPARE rd_s FROM @rd_q;
  EXECUTE rd_s;
  DEALLOCATE PREPARE rd_s;
END//

-- Inserts rows i = lo .. hi - 1 of batch b, version ver, with BLOBs of up to
-- maxpad bytes.
CREATE PROCEDURE rd.p_rows(b INT, ver INT, lo INT, hi INT, maxpad INT)
BEGIN
  IF b MOD 2 = 1 THEN
    INSERT INTO rd.b1 (b, i, ver, s, n, v, pad)
      SELECT b, k, ver, rd.f_x(b, k, ver),
             vsql_storage_test.STORED_INT::from_string(CAST(rd.f_x(b, k, ver) AS CHAR)),
             vsql_knn_index_test.KVECTOR::from_string(CONCAT('[', rd.f_x(b, k, ver), ',1,0,0]')),
             REPEAT(CHAR(65 + k MOD 26), FLOOR(RAND() * maxpad))
        FROM rd.seq WHERE k >= lo AND k < hi;
  ELSE
    INSERT INTO rd.b2 (b, i, ver, s, n, c, pad)
      SELECT b, k, ver, rd.f_x(b, k, ver),
             vsql_storage_test.STORED_INT::from_string(CAST(rd.f_x(b, k, ver) AS CHAR)),
             cv.c, REPEAT(CHAR(65 + k MOD 26), FLOOR(RAND() * maxpad))
        FROM rd.seq JOIN rd.cvals cv ON cv.x = rd.f_x(b, k, ver)
       WHERE k >= lo AND k < hi;
  END IF;
END//

-- One operation on a batch. Batches are locked through rd.batches first, and
-- run at READ COMMITTED, so two operations never wait for each other's rows
-- in b1 or b2. Transactions roll back on any error and pass it on.
CREATE PROCEDURE rd.p_op(op INT)
BEGIN
  DECLARE b INT DEFAULT FLOOR(5 + RAND() * 36);
  DECLARE m INT DEFAULT FLOOR(1 + RAND() * 300);
  DECLARE maxpad INT DEFAULT 3000;
  DECLARE ver INT;
  DECLARE n INT;
  DECLARE i INT;
  DECLARE tbl VARCHAR(8);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF op = 2 OR (op IN (3, 4, 5) AND RAND() < 0.2) THEN
    -- A large batch.
    SET b = FLOOR(1 + RAND() * 4);
    SET m = FLOOR(2000 + RAND() * 18001);
    SET maxpad = 16000;
  END IF;
  SET tbl = IF(b MOD 2 = 1, 'rd.b1', 'rd.b2');

  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  IF op = 5 THEN
    SELECT batches.ver, batches.n INTO ver, n FROM rd.batches WHERE batches.b = b
      LOCK IN SHARE MODE;
  ELSE
    SELECT batches.ver, batches.n INTO ver, n FROM rd.batches WHERE batches.b = b
      FOR UPDATE;
  END IF;

  CASE op
    WHEN 1 THEN
      -- Rewrite the batch: same keys as before, new rows.
      CALL rd.p_exec(CONCAT('DELETE FROM ', tbl, ' WHERE b = ', b));
      CALL rd.p_rows(b, ver + 1, 0, m, maxpad);
      UPDATE rd.batches SET batches.n = m, batches.ver = ver + 1 WHERE batches.b = b;
    WHEN 2 THEN
      -- The same for a large batch, in pieces of 2000 rows.
      CALL rd.p_exec(CONCAT('DELETE FROM ', tbl, ' WHERE b = ', b));
      SET i = 0;
      WHILE i < m DO
        CALL rd.p_rows(b, ver + 1, i, LEAST(i + 2000, m), maxpad);
        SET i = i + 2000;
      END WHILE;
      UPDATE rd.batches SET batches.n = m, batches.ver = ver + 1 WHERE batches.b = b;
    WHEN 3 THEN
      -- New version of every row: all custom values change.
      IF b MOD 2 = 1 THEN
        UPDATE rd.b1 SET b1.ver = ver + 1, b1.s = rd.f_x(b, b1.i, ver + 1),
          b1.n = vsql_storage_test.STORED_INT::from_string(CAST(rd.f_x(b, b1.i, ver + 1) AS CHAR)),
          b1.v = vsql_knn_index_test.KVECTOR::from_string(
                   CONCAT('[', rd.f_x(b, b1.i, ver + 1), ',1,0,0]'))
          WHERE b1.b = b;
      ELSE
        UPDATE rd.b2 JOIN rd.cvals cv ON cv.x = rd.f_x(b, b2.i, ver + 1)
          SET b2.ver = ver + 1, b2.s = cv.x,
          b2.n = vsql_storage_test.STORED_INT::from_string(CAST(cv.x AS CHAR)),
          b2.c = cv.c
          WHERE b2.b = b;
      END IF;
      UPDATE rd.batches SET batches.ver = ver + 1 WHERE batches.b = b;
    WHEN 4 THEN
      CALL rd.p_exec(CONCAT('DELETE FROM ', tbl, ' WHERE b = ', b));
      UPDATE rd.batches SET batches.n = 0, batches.ver = ver + 1 WHERE batches.b = b;
    WHEN 5 THEN
      -- Write one row again with the same values and a new BLOB.
      SET i = FLOOR(RAND() * GREATEST(n, 1));
      CALL rd.p_exec(CONCAT('UPDATE ', tbl, ' SET n = vsql_storage_test.STORED_INT::from_string(s), ',
                            'pad = REPEAT(''z'', ', FLOOR(RAND() * maxpad), ') WHERE b = ', b,
                            ' AND i = ', i));
    WHEN 6 THEN
      -- Rewrite the batch, add rows under a savepoint and roll them back.
      CALL rd.p_exec(CONCAT('DELETE FROM ', tbl, ' WHERE b = ', b));
      CALL rd.p_rows(b, ver + 1, 0, m, maxpad);
      SAVEPOINT sp;
      CALL rd.p_rows(b, ver + 1, m, m + 50, maxpad);
      CALL rd.p_exec(CONCAT('UPDATE ', tbl, ' SET pad = NULL WHERE b = ', b, ' AND i < 10'));
      ROLLBACK TO SAVEPOINT sp;
      UPDATE rd.batches SET batches.n = m, batches.ver = ver + 1 WHERE batches.b = b;
  END CASE;

  IF op <> 5 AND RAND() < 0.2 THEN ROLLBACK; ELSE COMMIT; END IF;
END//

-- Compares secondary index idx of table t with the clustered index, both
-- ways, and adds the differences to rd.bad.
CREATE PROCEDURE rd.p_idx_check(t VARCHAR(8), idx VARCHAR(8))
BEGIN
  CALL rd.p_exec(CONCAT('SELECT COUNT(*) INTO @rd_n FROM rd.', t, ' FORCE INDEX (PRIMARY)'));
  SET @rd_pk = @rd_n;
  CALL rd.p_exec(CONCAT('SELECT COUNT(*) INTO @rd_n FROM rd.', t, ' FORCE INDEX (', idx, ')'));
  IF @rd_pk <> @rd_n THEN
    INSERT INTO rd.bad VALUES (CONCAT(t, ' ', idx, ' has ', @rd_n, ' entries, PRIMARY ', @rd_pk));
  END IF;
  CALL rd.p_exec(CONCAT(
    'INSERT INTO rd.bad SELECT /*+ NO_MERGE(x) NO_MERGE(y) */ CONCAT(''', t, ' ', idx,
    ' entry without row: '', x.s, '' '', x.b, '','', x.i) FROM (SELECT s, b, i FROM rd.', t,
    ' FORCE INDEX (', idx, ')) x LEFT JOIN (SELECT s, b, i FROM rd.', t,
    ' FORCE INDEX (PRIMARY)) y USING (s, b, i) WHERE y.b IS NULL LIMIT 5'));
  CALL rd.p_exec(CONCAT(
    'INSERT INTO rd.bad SELECT /*+ NO_MERGE(x) NO_MERGE(y) */ CONCAT(''', t, ' ', idx,
    ' no entry for row: '', x.s, '' '', x.b, '','', x.i) FROM (SELECT s, b, i FROM rd.', t,
    ' FORCE INDEX (PRIMARY)) x LEFT JOIN (SELECT s, b, i FROM rd.', t,
    ' FORCE INDEX (', idx, ')) y USING (s, b, i) WHERE y.b IS NULL LIMIT 5'));
END//

-- '(x, 1)' for x in 0..99990, 1000 rows per statement.
CREATE PROCEDURE rd.p_fill_cvals()
BEGIN
  DECLARE lo INT DEFAULT 0;
  DECLARE x INT;
  DECLARE q MEDIUMTEXT;
  WHILE lo < 99991 DO
    SET q = 'INSERT INTO rd.cvals VALUES ';
    SET x = lo;
    WHILE x < LEAST(lo + 1000, 99991) DO
      SET q = CONCAT(q, IF(x = lo, '', ', '), '(', x, ', ''(', x, ', 1)'')');
      SET x = x + 1;
    END WHILE;
    CALL rd.p_exec(q);
    SET lo = lo + 1000;
  END WHILE;
END//

DELIMITER ;

CALL rd.p_fill_cvals();
