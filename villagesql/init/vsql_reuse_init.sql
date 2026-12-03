-- Run once per fresh datadir, before pstress step 1.
-- Tables with column store columns (STORED_INT, KVECTOR) and custom
-- indexes, whose rows are deleted and inserted again with the same primary
-- keys over and over (grammar/vsql_reuse_dml.sql). A new row can then reuse
-- the delete-marked record of an old one while purge works on it.
--
-- Every row has a text column s with the value its custom columns were
-- written with in the same statement: n = s, v = '[s,1,0,0]', c =
-- '(s, 1)'. init/vsql_reuse_check.sql compares them, and compares each
-- secondary index with the clustered index.
--
-- Custom values are written as literals in dynamic SQL: a computed custom
-- value is rejected, and a routine cannot have a custom type parameter.
--
-- No SVECTOR column yet: a primary key UPDATE that waits for a lock makes
-- vsql_vector's column store assert within seconds (KNN-32).

SET PERSIST vsql_allow_preview_extensions = ON;
INSTALL EXTENSION vsql_storage_test;
INSTALL EXTENSION vsql_knn_index_test;
INSTALL EXTENSION vsql_cube;

CREATE DATABASE ru;
USE ru;

-- Column store only.
CREATE TABLE r1 (
  id INT PRIMARY KEY,
  g INT NOT NULL,
  n STORED_INT,
  s VARCHAR(16),
  KEY k_g (g)
);

-- Two column stores in one row.
CREATE TABLE r2 (
  id INT PRIMARY KEY,
  g INT NOT NULL,
  n STORED_INT,
  v KVECTOR,
  s VARCHAR(16),
  KEY k_g (g),
  KEY k_s (s)
);

-- Column store and a custom index with a mapping B-tree.
CREATE TABLE r3 (
  id INT PRIMARY KEY,
  g INT NOT NULL,
  v KVECTOR NOT NULL,
  s VARCHAR(16),
  KEY k_g (g),
  INDEX iv (v) USING EXTENDED(vsql_knn_index_test.kvec_l2)
);

-- Composite primary key: a = id MOD 13, b = 'x', 'y' or 'z' from id MOD 3.
CREATE TABLE r4 (
  a INT NOT NULL,
  b VARCHAR(8) NOT NULL,
  g INT NOT NULL,
  n STORED_INT,
  s VARCHAR(16),
  PRIMARY KEY (a, b),
  KEY k_g (g)
);

-- A custom index without a mapping B-tree, on an in-row type.
CREATE TABLE r5 (
  id INT PRIMARY KEY,
  g INT NOT NULL,
  c `cube`(2) NOT NULL,
  s VARCHAR(16),
  KEY k_g (g),
  INDEX ic (c) USING EXTENDED(vsql_cube.rtree)
);

DELIMITER //

-- The column list of table t, and the value list for a row with key id, group
-- g and value x.
CREATE FUNCTION ru.f_cols(t VARCHAR(8)) RETURNS VARCHAR(64) DETERMINISTIC
BEGIN
  RETURN CASE t
    WHEN 'r1' THEN '(id, g, n, s)'
    WHEN 'r2' THEN '(id, g, n, v, s)'
    WHEN 'r3' THEN '(id, g, v, s)'
    WHEN 'r4' THEN '(a, b, g, n, s)'
    WHEN 'r5' THEN '(id, g, c, s)'
  END;
END//

CREATE FUNCTION ru.f_vals(t VARCHAR(8), id INT, g INT, x INT)
  RETURNS VARCHAR(256) DETERMINISTIC
BEGIN
  DECLARE vec VARCHAR(64) DEFAULT CONCAT('''[', x, ',1,0,0]''');
  RETURN CASE t
    WHEN 'r1' THEN CONCAT('(', id, ', ', g, ', ''', x, ''', ''', x, ''')')
    WHEN 'r2' THEN CONCAT('(', id, ', ', g, ', ''', x, ''', ', vec, ', ''', x, ''')')
    WHEN 'r3' THEN CONCAT('(', id, ', ', g, ', ', vec, ', ''', x, ''')')
    WHEN 'r4' THEN CONCAT('(', id MOD 13, ', ''', ELT(1 + id MOD 3, 'x', 'y', 'z'),
                          ''', ', g, ', ''', x, ''', ''', x, ''')')
    WHEN 'r5' THEN CONCAT('(', id, ', ', g, ', ''(', x, ', 1)'', ''', x, ''')')
  END;
END//

-- SET clause that writes value x to every custom column and to s.
CREATE FUNCTION ru.f_set(t VARCHAR(8), x INT) RETURNS VARCHAR(256) DETERMINISTIC
BEGIN
  DECLARE vec VARCHAR(64) DEFAULT CONCAT('''[', x, ',1,0,0]''');
  RETURN CONCAT(CASE t
    WHEN 'r1' THEN CONCAT('n = ''', x, '''')
    WHEN 'r2' THEN CONCAT('n = ''', x, ''', v = ', vec)
    WHEN 'r3' THEN CONCAT('v = ', vec)
    WHEN 'r4' THEN CONCAT('n = ''', x, '''')
    WHEN 'r5' THEN CONCAT('c = ''(', x, ', 1)''')
  END, ', s = ''', x, '''');
END//

-- The same with VALUES(), for ON DUPLICATE KEY UPDATE.
CREATE FUNCTION ru.f_odku(t VARCHAR(8)) RETURNS VARCHAR(128) DETERMINISTIC
BEGIN
  RETURN CASE t
    WHEN 'r1' THEN 'n = VALUES(n), s = VALUES(s)'
    WHEN 'r2' THEN 'n = VALUES(n), v = VALUES(v), s = VALUES(s)'
    WHEN 'r3' THEN 'v = VALUES(v), s = VALUES(s)'
    WHEN 'r4' THEN 'n = VALUES(n), s = VALUES(s)'
    WHEN 'r5' THEN 'c = VALUES(c), s = VALUES(s)'
  END;
END//

-- WHERE condition for the row with key id.
CREATE FUNCTION ru.f_key(t VARCHAR(8), id INT) RETURNS VARCHAR(64) DETERMINISTIC
BEGIN
  IF t = 'r4' THEN
    RETURN CONCAT('a = ', id MOD 13, ' AND b = ''', ELT(1 + id MOD 3, 'x', 'y', 'z'), '''');
  END IF;
  RETURN CONCAT('id = ', id);
END//

CREATE PROCEDURE ru.p_exec(q TEXT)
BEGIN
  SET @ru_q = q;
  PREPARE ru_s FROM @ru_q;
  EXECUTE ru_s;
  DEALLOCATE PREPARE ru_s;
END//

-- One operation on table t that deletes a row, inserts one, or both, on a key
-- in 1..40. Transactions roll back on any error and pass it on.
CREATE PROCEDURE ru.p_op(t VARCHAR(8), op INT)
BEGIN
  DECLARE id INT DEFAULT FLOOR(1 + RAND() * 40);
  DECLARE id2 INT DEFAULT FLOOR(1 + RAND() * 40);
  DECLARE g INT DEFAULT FLOOR(RAND() * 8);
  DECLARE x INT DEFAULT FLOOR(RAND() * 1000);
  DECLARE i INT DEFAULT 0;
  DECLARE tbl VARCHAR(16) DEFAULT CONCAT('ru.', t);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  CASE op
    WHEN 1 THEN
      CALL ru.p_exec(CONCAT('INSERT INTO ', tbl, ' ', ru.f_cols(t), ' VALUES ',
                            ru.f_vals(t, id, g, x)));
    WHEN 2 THEN
      CALL ru.p_exec(CONCAT('INSERT IGNORE INTO ', tbl, ' ', ru.f_cols(t), ' VALUES ',
                            ru.f_vals(t, id, g, x)));
    WHEN 3 THEN
      CALL ru.p_exec(CONCAT('REPLACE INTO ', tbl, ' ', ru.f_cols(t), ' VALUES ',
                            ru.f_vals(t, id, g, x)));
    WHEN 4 THEN
      CALL ru.p_exec(CONCAT('INSERT INTO ', tbl, ' ', ru.f_cols(t), ' VALUES ',
                            ru.f_vals(t, id, g, x),
                            ' ON DUPLICATE KEY UPDATE g = g + 1, ', ru.f_odku(t)));
    WHEN 5 THEN
      CALL ru.p_exec(CONCAT('DELETE FROM ', tbl, ' WHERE ', ru.f_key(t, id)));
    WHEN 6 THEN
      -- Delete and insert the same key in one transaction.
      START TRANSACTION;
      CALL ru.p_exec(CONCAT('DELETE FROM ', tbl, ' WHERE ', ru.f_key(t, id)));
      CALL ru.p_exec(CONCAT('INSERT INTO ', tbl, ' ', ru.f_cols(t), ' VALUES ',
                            ru.f_vals(t, id, g, x)));
      IF RAND() < 0.3 THEN ROLLBACK; ELSE COMMIT; END IF;
    WHEN 7 THEN
      -- Move a row to another key.
      IF t = 'r4' THEN
        CALL ru.p_exec(CONCAT('UPDATE ', tbl, ' SET a = ', id2 MOD 13, ', b = ''',
                              ELT(1 + id2 MOD 3, 'x', 'y', 'z'), ''' WHERE ',
                              ru.f_key(t, id)));
      ELSE
        CALL ru.p_exec(CONCAT('UPDATE ', tbl, ' SET id = ', id2, ' WHERE id = ', id));
      END IF;
    WHEN 8 THEN
      CALL ru.p_exec(CONCAT('UPDATE ', tbl, ' SET g = ', g, ', ', ru.f_set(t, x),
                            ' WHERE ', ru.f_key(t, id)));
    WHEN 9 THEN
      -- Delete, then insert under a savepoint that is rolled back, then insert
      -- again.
      START TRANSACTION;
      CALL ru.p_exec(CONCAT('DELETE FROM ', tbl, ' WHERE ', ru.f_key(t, id)));
      SAVEPOINT sp;
      CALL ru.p_exec(CONCAT('INSERT INTO ', tbl, ' ', ru.f_cols(t), ' VALUES ',
                            ru.f_vals(t, id, g, x)));
      ROLLBACK TO SAVEPOINT sp;
      CALL ru.p_exec(CONCAT('INSERT INTO ', tbl, ' ', ru.f_cols(t), ' VALUES ',
                            ru.f_vals(t, id, g + 1, x + 1)));
      IF RAND() < 0.3 THEN ROLLBACK; ELSE COMMIT; END IF;
    WHEN 10 THEN
      -- Delete a range of keys and insert them again.
      START TRANSACTION;
      CALL ru.p_exec(CONCAT('DELETE FROM ', tbl, ' WHERE ',
                            IF(t = 'r4', 'a', 'id'), ' BETWEEN ',
                            IF(t = 'r4', id MOD 13, id), ' AND ',
                            IF(t = 'r4', id MOD 13 + 2, id + 5)));
      IF RAND() < 0.5 THEN COMMIT; START TRANSACTION; END IF;
      WHILE i < 6 DO
        CALL ru.p_exec(CONCAT('INSERT IGNORE INTO ', tbl, ' ', ru.f_cols(t), ' VALUES ',
                              ru.f_vals(t, id + i, g, x + i)));
        SET i = i + 1;
      END WHILE;
      IF RAND() < 0.2 THEN ROLLBACK; ELSE COMMIT; END IF;
  END CASE;
END//

-- Compares s with the custom columns of every row of table t, and adds the
-- rows that differ to ru.bad.
CREATE PROCEDURE ru.p_verify(t VARCHAR(8))
BEGIN
  DECLARE done INT DEFAULT 0;
  DECLARE k VARCHAR(64);
  DECLARE x VARCHAR(16);
  DECLARE cur CURSOR FOR SELECT q_key, q_s FROM ru.vrows;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;

  DROP TEMPORARY TABLE IF EXISTS ru.vrows;
  CREATE TEMPORARY TABLE ru.vrows (q_key VARCHAR(64), q_s VARCHAR(16));
  CALL ru.p_exec(CONCAT('INSERT INTO ru.vrows SELECT ',
                        IF(t = 'r4', 'CONCAT(''a = '', a, '' AND b = '''''', b, '''''''')',
                           'CONCAT(''id = '', id)'),
                        ', s FROM ru.', t));
  OPEN cur;
  rl: LOOP
    FETCH cur INTO k, x;
    IF done THEN LEAVE rl; END IF;
    CALL ru.p_exec(CONCAT('SELECT COUNT(*) INTO @ru_ok FROM ru.', t, ' WHERE ', k,
      CASE t
        WHEN 'r1' THEN CONCAT(' AND n = ''', x, '''')
        WHEN 'r2' THEN CONCAT(' AND n = ''', x, ''' AND v = ''[', x, ',1,0,0]''')
        WHEN 'r3' THEN CONCAT(' AND v = ''[', x, ',1,0,0]''')
        WHEN 'r4' THEN CONCAT(' AND n = ''', x, '''')
        WHEN 'r5' THEN CONCAT(' AND c = ''(', x, ', 1)''')
      END));
    IF @ru_ok <> 1 THEN
      INSERT INTO ru.bad VALUES (t, k, x);
    END IF;
  END LOOP;
  CLOSE cur;
  DROP TEMPORARY TABLE ru.vrows;
END//

DELIMITER ;

CREATE TABLE ru.bad (t VARCHAR(8), k VARCHAR(64), s VARCHAR(16));

-- Start with every key present.
DELIMITER //
CREATE PROCEDURE ru.p_fill()
BEGIN
  DECLARE i INT DEFAULT 1;
  WHILE i <= 40 DO
    CALL ru.p_exec(CONCAT('INSERT IGNORE INTO ru.r1 ', ru.f_cols('r1'), ' VALUES ', ru.f_vals('r1', i, i MOD 8, i)));
    CALL ru.p_exec(CONCAT('INSERT IGNORE INTO ru.r2 ', ru.f_cols('r2'), ' VALUES ', ru.f_vals('r2', i, i MOD 8, i)));
    CALL ru.p_exec(CONCAT('INSERT IGNORE INTO ru.r3 ', ru.f_cols('r3'), ' VALUES ', ru.f_vals('r3', i, i MOD 8, i)));
    CALL ru.p_exec(CONCAT('INSERT IGNORE INTO ru.r4 ', ru.f_cols('r4'), ' VALUES ', ru.f_vals('r4', i, i MOD 8, i)));
    CALL ru.p_exec(CONCAT('INSERT IGNORE INTO ru.r5 ', ru.f_cols('r5'), ' VALUES ', ru.f_vals('r5', i, i MOD 8, i)));
    SET i = i + 1;
  END WHILE;
END//
DELIMITER ;
CALL ru.p_fill();

-- Compares secondary index idx of table t (columns cols, then the primary key
-- pk) with the clustered index, both ways, and adds the differences to ru.bad.
DELIMITER //
CREATE PROCEDURE ru.p_idx_check(t VARCHAR(8), idx VARCHAR(8), cols VARCHAR(32),
                                pk VARCHAR(16))
BEGIN
  DECLARE n_pk INT;
  DECLARE n_ix INT;
  CALL ru.p_exec(CONCAT('SELECT COUNT(*) INTO @ru_n FROM ru.', t, ' FORCE INDEX (PRIMARY)'));
  SET n_pk = @ru_n;
  CALL ru.p_exec(CONCAT('SELECT COUNT(*) INTO @ru_n FROM ru.', t, ' FORCE INDEX (', idx, ')'));
  SET n_ix = @ru_n;
  IF n_pk <> n_ix THEN
    INSERT INTO ru.bad VALUES (t, CONCAT(idx, ' has ', n_ix, ' entries, PRIMARY ', n_pk), NULL);
  END IF;
  -- Index entries without a row, then rows without an index entry.
  CALL ru.p_exec(CONCAT(
    'INSERT INTO ru.bad SELECT /*+ NO_MERGE(x) NO_MERGE(y) */ ''', t, ''', CONCAT(''', idx,
    ' entry without row: '', CONCAT_WS('','', x.', REPLACE(CONCAT(cols, ',', pk), ',', ', x.'),
    ')), NULL FROM (SELECT ', cols, ', ', pk, ' FROM ru.', t, ' FORCE INDEX (', idx,
    ')) x LEFT JOIN (SELECT ', cols, ', ', pk, ' FROM ru.', t,
    ' FORCE INDEX (PRIMARY)) y USING (', cols, ', ', pk, ') WHERE y.', SUBSTRING_INDEX(pk, ',', 1),
    ' IS NULL LIMIT 5'));
  CALL ru.p_exec(CONCAT(
    'INSERT INTO ru.bad SELECT /*+ NO_MERGE(x) NO_MERGE(y) */ ''', t, ''', CONCAT(''', idx,
    ' no entry for row: '', CONCAT_WS('','', x.', REPLACE(CONCAT(cols, ',', pk), ',', ', x.'),
    ')), NULL FROM (SELECT ', cols, ', ', pk, ' FROM ru.', t, ' FORCE INDEX (PRIMARY)) x',
    ' LEFT JOIN (SELECT ', cols, ', ', pk, ' FROM ru.', t, ' FORCE INDEX (', idx,
    ')) y USING (', cols, ', ', pk, ') WHERE y.', SUBSTRING_INDEX(pk, ',', 1),
    ' IS NULL LIMIT 5'));
END//
DELIMITER ;
