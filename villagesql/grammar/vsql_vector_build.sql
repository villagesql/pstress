CALL vsql.p_vv_rebuild('vv1', 'iv', '(v hnsw_l2) USING EXTENDED(hnsw) WITH (M = 8, ef_construction = 32)')
CALL vsql.p_vv_rebuild('vv2', 'iv', '(v hnsw_cosine) USING EXTENDED(hnsw)')
ALTER TABLE vsql.vv2 ADD INDEX iv2 (v hnsw_l2) USING EXTENDED(hnsw)
ALTER TABLE vsql.vv2 DROP INDEX iv2
CALL vsql.p_vv_rebuild('vv3', 'iv', '(v hnsw_inner_product) USING EXTENDED(hnsw) WITH (M = 16, ef_construction = 64)')
CREATE INDEX iv3 ON vsql.vv4 (v hnsw_l2) USING EXTENDED(hnsw)
DROP INDEX iv3 ON vsql.vv4
CALL vsql.p_vv_rebuild('vv5', 'iv', '(v hnsw_l1) USING EXTENDED(hnsw) WITH (M = 4, ef_construction = 16)')
CALL vsql.p_vv_rebuild('vv5', 'iw', '(w hnsw_l2) USING EXTENDED(hnsw)')
