CALL rd.p_op(1)
CALL rd.p_op(1)
CALL rd.p_op(1)
CALL rd.p_op(1)
CALL rd.p_op(1)
CALL rd.p_op(1)
CALL rd.p_op(2)
CALL rd.p_op(3)
CALL rd.p_op(3)
CALL rd.p_op(3)
CALL rd.p_op(4)
CALL rd.p_op(4)
CALL rd.p_op(5)
CALL rd.p_op(5)
CALL rd.p_op(5)
CALL rd.p_op(5)
CALL rd.p_op(5)
CALL rd.p_op(5)
CALL rd.p_op(6)
CALL rd.p_op(6)
CALL rd.p_op(6)
SELECT COUNT(*), MIN(s), MAX(s) FROM rd.b1 WHERE b = 1 + 2 * FLOOR(RAND() * 20)
SELECT COUNT(*), MIN(s), MAX(s) FROM rd.b2 WHERE b = 2 + 2 * FLOOR(RAND() * 20)
SELECT b, i FROM rd.b1 FORCE INDEX (k_s) WHERE s LIKE '12%'
SELECT b, i FROM rd.b2 FORCE INDEX (k_s) WHERE s LIKE '12%' FOR UPDATE SKIP LOCKED
SELECT b, i, s FROM rd.b1 ORDER BY vsql_knn_index_test.kvec_l2_distance(v, '[5000,1,0,0]') LIMIT 10
SELECT b, i, s FROM rd.b2 ORDER BY cube_distance(c, '(5000, 1)') LIMIT 10
SELECT b, n, ver FROM rd.batches WHERE b <= 4
