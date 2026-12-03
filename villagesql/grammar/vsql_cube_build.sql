CALL vsql.p_cb_rebuild('cb1', 'ic', '(c) USING EXTENDED(vsql_cube.rtree)')
CREATE INDEX il1 ON vsql.cb1 (c cube_rtree_l1) USING EXTENDED(vsql_cube.rtree)
DROP INDEX il1 ON vsql.cb1
CALL vsql.p_cb_rebuild('cb2', 'ic', '(c) USING EXTENDED(vsql_cube.rtree)')
CALL vsql.p_cb_rebuild('cb3', 'il1', '(c cube_rtree_l1) USING EXTENDED(vsql_cube.rtree)')
CALL vsql.p_cb_rebuild('cb3', 'ilinf', '(c cube_rtree_linf) USING EXTENDED(vsql_cube.rtree)')
CALL vsql.p_cb_rebuild('cb4', 'ic', '(c) USING EXTENDED(vsql_cube.rtree)')
CALL vsql.p_cb_rebuild('cb5', 'ic', '(c) USING EXTENDED(vsql_cube.rtree)')
CALL vsql.p_cb_rebuild('cb6', 'ic', '(c) USING EXTENDED(vsql_cube.rtree)')
