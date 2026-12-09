CALL ru.p_op('r1', 1)
CALL ru.p_op('r1', 2)
CALL ru.p_op('r1', 3)
CALL ru.p_op('r1', 3)
CALL ru.p_op('r1', 4)
CALL ru.p_op('r1', 4)
CALL ru.p_op('r1', 5)
CALL ru.p_op('r1', 5)
CALL ru.p_op('r1', 5)
CALL ru.p_op('r1', 6)
CALL ru.p_op('r1', 6)
CALL ru.p_op('r1', 7)
CALL ru.p_op('r1', 8)
CALL ru.p_op('r1', 9)
CALL ru.p_op('r1', 10)
CALL ru.p_op('r2', 1)
CALL ru.p_op('r2', 2)
CALL ru.p_op('r2', 3)
CALL ru.p_op('r2', 3)
CALL ru.p_op('r2', 4)
CALL ru.p_op('r2', 4)
CALL ru.p_op('r2', 5)
CALL ru.p_op('r2', 5)
CALL ru.p_op('r2', 5)
CALL ru.p_op('r2', 6)
CALL ru.p_op('r2', 6)
CALL ru.p_op('r2', 7)
CALL ru.p_op('r2', 8)
CALL ru.p_op('r2', 9)
CALL ru.p_op('r2', 10)
CALL ru.p_op('r3', 1)
CALL ru.p_op('r3', 2)
CALL ru.p_op('r3', 3)
CALL ru.p_op('r3', 3)
CALL ru.p_op('r3', 4)
CALL ru.p_op('r3', 4)
CALL ru.p_op('r3', 5)
CALL ru.p_op('r3', 5)
CALL ru.p_op('r3', 5)
CALL ru.p_op('r3', 6)
CALL ru.p_op('r3', 6)
CALL ru.p_op('r3', 7)
CALL ru.p_op('r3', 8)
CALL ru.p_op('r3', 9)
CALL ru.p_op('r3', 10)
CALL ru.p_op('r4', 1)
CALL ru.p_op('r4', 2)
CALL ru.p_op('r4', 3)
CALL ru.p_op('r4', 3)
CALL ru.p_op('r4', 4)
CALL ru.p_op('r4', 4)
CALL ru.p_op('r4', 5)
CALL ru.p_op('r4', 5)
CALL ru.p_op('r4', 5)
CALL ru.p_op('r4', 6)
CALL ru.p_op('r4', 6)
CALL ru.p_op('r4', 7)
CALL ru.p_op('r4', 8)
CALL ru.p_op('r4', 9)
CALL ru.p_op('r4', 10)
CALL ru.p_op('r5', 1)
CALL ru.p_op('r5', 2)
CALL ru.p_op('r5', 3)
CALL ru.p_op('r5', 3)
CALL ru.p_op('r5', 4)
CALL ru.p_op('r5', 4)
CALL ru.p_op('r5', 5)
CALL ru.p_op('r5', 5)
CALL ru.p_op('r5', 5)
CALL ru.p_op('r5', 6)
CALL ru.p_op('r5', 6)
CALL ru.p_op('r5', 7)
CALL ru.p_op('r5', 8)
CALL ru.p_op('r5', 9)
CALL ru.p_op('r5', 10)
SELECT COUNT(*) FROM ru.r1 FORCE INDEX (k_g) WHERE g = FLOOR(RAND() * 8)
SELECT id, s FROM ru.r1 FORCE INDEX (k_g) WHERE g BETWEEN 2 AND 5
SELECT id FROM ru.r1 FORCE INDEX (k_g) WHERE g < 4 FOR UPDATE
SELECT id FROM ru.r1 FORCE INDEX (k_g) WHERE g >= 4 LOCK IN SHARE MODE
SELECT COUNT(*) FROM ru.r2 FORCE INDEX (k_g) WHERE g = FLOOR(RAND() * 8)
SELECT id, s FROM ru.r2 FORCE INDEX (k_g) WHERE g BETWEEN 2 AND 5
SELECT id FROM ru.r2 FORCE INDEX (k_g) WHERE g < 4 FOR UPDATE
SELECT id FROM ru.r2 FORCE INDEX (k_g) WHERE g >= 4 LOCK IN SHARE MODE
SELECT COUNT(*) FROM ru.r3 FORCE INDEX (k_g) WHERE g = FLOOR(RAND() * 8)
SELECT id, s FROM ru.r3 FORCE INDEX (k_g) WHERE g BETWEEN 2 AND 5
SELECT id FROM ru.r3 FORCE INDEX (k_g) WHERE g < 4 FOR UPDATE
SELECT id FROM ru.r3 FORCE INDEX (k_g) WHERE g >= 4 LOCK IN SHARE MODE
SELECT COUNT(*) FROM ru.r4 FORCE INDEX (k_g) WHERE g = FLOOR(RAND() * 8)
SELECT a, b, s FROM ru.r4 FORCE INDEX (k_g) WHERE g BETWEEN 2 AND 5
SELECT a, b FROM ru.r4 FORCE INDEX (k_g) WHERE g < 4 FOR UPDATE
SELECT a, b FROM ru.r4 FORCE INDEX (k_g) WHERE g >= 4 LOCK IN SHARE MODE
SELECT COUNT(*) FROM ru.r5 FORCE INDEX (k_g) WHERE g = FLOOR(RAND() * 8)
SELECT id, s FROM ru.r5 FORCE INDEX (k_g) WHERE g BETWEEN 2 AND 5
SELECT id FROM ru.r5 FORCE INDEX (k_g) WHERE g < 4 FOR UPDATE
SELECT id FROM ru.r5 FORCE INDEX (k_g) WHERE g >= 4 LOCK IN SHARE MODE
SELECT id, s FROM ru.r2 FORCE INDEX (k_s) WHERE s LIKE '1%'
SELECT n, v FROM ru.r2 FORCE INDEX (k_g) WHERE g = 3
SELECT id FROM ru.r3 ORDER BY vsql_knn_index_test.kvec_l2_distance(v, '[500,1,0,0]') LIMIT 5
SELECT id FROM ru.r3 ORDER BY vsql_knn_index_test.kvec_l2_distance(v, '[0,0,0,0]') LIMIT 50
SELECT id FROM ru.r3 WHERE g = 2 ORDER BY vsql_knn_index_test.kvec_l2_distance(v, '[100,1,0,0]') LIMIT 5
SELECT id FROM ru.r5 ORDER BY cube_distance(c, '(500, 1)') LIMIT 5
SELECT id FROM ru.r5 ORDER BY cube_distance(c, '(0, 0)') LIMIT 50
START TRANSACTION WITH CONSISTENT SNAPSHOT
SELECT COUNT(*) FROM ru.r1 FORCE INDEX (k_g)
COMMIT
ROLLBACK
SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED
SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ
SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED
