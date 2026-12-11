##############################################################
# Project : RISC-V FPU CPU (datapath) - 45nm DC -> Innovus MMMC
##############################################################

create_library_set -name "fast" -timing [list ./library/liberty/fast_vdd1v2_basicCells.lib]
create_library_set -name "slow" -timing [list ./library/liberty/slow_vdd1v0_basicCells.lib]

create_rc_corner -name "rc_best" -preRoute_res 1.34236 -postRoute_res 1.34236 -preRoute_cap 1.10066 -postRoute_cap 0.960235 -postRoute_xcap 1.22327 -preRoute_clkres 0 -preRoute_clkcap 0 -postRoute_clkcap {0.969117 0 0} -T 0 -qx_tech_file ./library/tech/qrc/rcbest/qrcTechFile
create_rc_corner -name "rc_worst" -preRoute_res 1.34236 -postRoute_res 1.34236 -preRoute_cap 1.10066 -postRoute_cap 0.960234 -postRoute_xcap 1.22327 -preRoute_clkres 0 -preRoute_clkcap 0 -postRoute_clkcap {0.969117 0 0} -T 125 -qx_tech_file ./library/tech/qrc/rcworst/qrcTechFile

create_delay_corner -name slow_rcworst -library_set slow -rc_corner rc_worst
create_delay_corner -name fast_rcbest  -library_set fast -rc_corner rc_best

create_constraint_mode -name functional -sdc_files [list scripts/datapath_innovus.sdc]

create_analysis_view -name func_slow_rcworst -constraint_mode functional -delay_corner slow_rcworst
create_analysis_view -name func_fast_rcbest  -constraint_mode functional -delay_corner fast_rcbest

set_analysis_view -setup [list func_slow_rcworst] -hold [list func_fast_rcbest]
