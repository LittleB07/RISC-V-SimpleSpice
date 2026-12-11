 
****************************************
Report : resources
Design : datapath
Version: N-2017.09-SP4
Date   : Thu Dec 10 17:25:15 2026
****************************************


Resource Report for this hierarchy in file ../source/datapath.v
=============================================================================
| Cell           | Module         | Parameters | Contained Operations       |
=============================================================================
| add_x_1        | DW01_add       | width=32   | add_26 (datapath.v:26)     |
| ne_x_5         | DW_cmp         | width=32   | ne_34 (datapath.v:34)      |
| ne_x_6         | DW_cmp         | width=32   | ne_35 (datapath.v:35)      |
| add_x_10       | DW01_add       | width=32   | add_44 (datapath.v:44)     |
| eq_x_11        | DW_cmp         | width=5    | eq_82 (datapath.v:82)      |
| eq_x_12        | DW_cmp         | width=5    | eq_83 (datapath.v:83)      |
| eq_x_13        | DW_cmp         | width=5    | eq_86 (datapath.v:86)      |
| eq_x_14        | DW_cmp         | width=5    | eq_87 (datapath.v:87)      |
=============================================================================


Datapath Extraction Report

Information: Operator associated with resources 'add_26 (datapath.v:26)' in design 'datapath' breaks the datapath extraction because there is leakage due to truncation on its fanout to operator of resources 'C326 (datapath.v:26)'.  (HDL-120)


Implementation Report
===============================================================================
|                    |                  | Current            | Set            |
| Cell               | Module           | Implementation     | Implementation |
===============================================================================
| add_x_1            | DW01_add         | apparch (area)     |                |
| ne_x_5             | DW_cmp           | apparch (area)     |                |
| ne_x_6             | DW_cmp           | apparch (area)     |                |
| add_x_10           | DW01_add         | apparch (area)     |                |
| eq_x_11            | DW_cmp           | apparch (area)     |                |
| eq_x_12            | DW_cmp           | apparch (area)     |                |
| eq_x_13            | DW_cmp           | apparch (area)     |                |
| eq_x_14            | DW_cmp           | apparch (area)     |                |
===============================================================================

1
