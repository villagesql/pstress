CALL ci.p_ci_rebuild('k1', 'iv', '(v) USING EXTENDED(vsql_knn_index_test.kvec_l2)')
CREATE INDEX iv2 ON ci.k1 (v kvec_profile_cos) USING EXTENDED(vsql_knn_index_test.kvec_cos)
DROP INDEX iv2 ON ci.k1
CALL ci.p_ci_rebuild('k2', 'il2', '(v) USING EXTENDED(vsql_knn_index_test.kvec_l2)')
CALL ci.p_ci_rebuild('k2', 'icos', '(v kvec_profile_cos) USING EXTENDED(vsql_knn_index_test.kvec_cos)')
CALL ci.p_ci_rebuild('k3', 'iv', '(v) USING EXTENDED(vsql_knn_index_test.kvec_l2)')
CALL ci.p_ci_rebuild('k3', 'iw', '(w kvec_profile_cos) USING EXTENDED(vsql_knn_index_test.kvec_cos)')
ALTER TABLE ci.k4 ADD INDEX iv (v) USING EXTENDED(vsql_knn_index_test.kvec_l2)
CREATE INDEX ic ON ci.k4 (v kvec_profile_cos) USING EXTENDED(vsql_knn_index_test.kvec_cos)
ALTER TABLE ci.k4 DROP INDEX iv
DROP INDEX ic ON ci.k4
CALL ci.p_ci_rebuild('d1', 'ia', '(a) USING EXTENDED(dummy_index_hnsw)')
CALL ci.p_ci_rebuild('e1', 'ia', '(a) USING EXTENDED(ext_index)')
