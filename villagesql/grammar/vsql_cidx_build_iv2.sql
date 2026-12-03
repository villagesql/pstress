CREATE INDEX iv2 ON ci.k1 (v kvec_profile_cos) USING EXTENDED(vsql_knn_index_test.kvec_cos)
DROP INDEX iv2 ON ci.k1
