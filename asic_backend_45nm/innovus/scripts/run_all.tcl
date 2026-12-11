##############################################################
# Project : RISC-V FPU CPU (datapath) - Innovus 17.1 Full P&R
# Input   : Synopsys DC 45nm (gsclib045) Netlist & SDC
##############################################################

set design "datapath"
setMultiCpuUsage -localCpu 8

file mkdir data/01_import data/02_floorplan data/03_powerplan
file mkdir data/04_placeopt data/05_clock data/06_clockopt
file mkdir data/07_route data/08_routeopt data/09_chipfinish
file mkdir reports/03_powerplan reports/04_placeopt reports/05_clock
file mkdir reports/06_clockopt reports/07_route reports/08_routeopt reports/09_chipfinish

# Step 01: Design Import
puts "=== STEP 01: DESIGN IMPORT ==="
set init_top_cell $design
setImportMode -keepEmptyModule true
set init_lef_file [list ./library/tech/tlef/gsclib045_tech.lef ./library/lef/gsclib045_macro.lef]
set init_verilog [list ../cpu_dc_45nm/mapped/datapath.v]
set init_pwr_net "VDD"
set init_gnd_net "VSS"
set init_mmmc_file "scripts/viewDefinition.tcl"

init_design
setIoFlowFlag 0
globalNetConnect VDD -type pgpin -pin VDD -all
globalNetConnect VSS -type pgpin -pin VSS -all
globalNetConnect VDD -type tiehi -all
globalNetConnect VSS -type tielo -all
saveDesign data/01_import/01_import.enc

# Step 02: Floorplan (60% util, 15um margin, IO pins, EndCap, WellTap)
puts "=== STEP 02: FLOORPLAN ==="
floorPlan -site CoreSite -r 1.0 0.60 15 15 15 15
set die_box [dbGet top.fPlan.box]
set die_x1 [lindex $die_box 0 2]
set die_y1 [lindex $die_box 0 3]
set y_end  [expr {$die_y1 - 20.0}]

set input_ports  [dbGet [dbGet top.terms.direction input -p].name]
set output_ports [dbGet [dbGet top.terms.direction output -p].name]
editPin -pinWidth 0.08 -pinDepth 0.32 -fixOverlap 1 -unit MICRON -spreadDirection clockwise -layer 5 -spreadType range -start 0 20.0 -end 0 $y_end -pin $input_ports -fixedPin -side LEFT
editPin -pinWidth 0.08 -pinDepth 0.32 -fixOverlap 1 -unit MICRON -spreadDirection counterclockwise -layer 5 -spreadType range -start $die_x1 20.0 -end $die_x1 $y_end -pin $output_ports -fixedPin -side RIGHT
dbSet top.terms.pStatus fixed

setEndCapMode -reset
setEndCapMode -topEdge FILL1 -bottomEdge FILL1 -leftEdge FILL2 -rightEdge FILL2 -leftBottomCorner FILL1 -leftTopCorner FILL1 -rightBottomCorner FILL1 -rightTopCorner FILL1 -leftBottomEdge FILL2 -leftTopEdge FILL2 -rightBottomEdge FILL2 -rightTopEdge FILL2
addEndCap -prefix ENDCAP
addWellTap -prefix WELLTAP -cell DECAP8 -cellInterval 70 -checkerBoard
saveDesign data/02_floorplan/02_floorplan.enc

# Step 03: Power Planning (Core Ring + M8/M9 Stripes + M1 Followpins)
puts "=== STEP 03: POWER PLANNING ==="
setAddRingMode -reset
setAddRingMode -stacked_via_bottom_layer Metal1 -stacked_via_top_layer Metal9
addRing -nets {VDD VSS} -type core_rings -follow core -layer {top Metal9 bottom Metal9 left Metal8 right Metal8} -width {top 3.0 bottom 3.0 left 3.0 right 3.0} -spacing {top 1.5 bottom 1.5 left 1.5 right 1.5} -offset {top 3.0 bottom 3.0 left 3.0 right 3.0}

sroute -connect { corePin } -layerChangeRange { Metal1(1) Metal9(9) } -blockPinTarget { nearestTarget } -corePinTarget { firstAfterRowEnd } -allowJogging 1 -crossoverViaLayerRange { Metal1(1) Metal9(9) } -nets { VDD VSS } -allowLayerChange 1 -targetViaLayerRange { Metal1(1) Metal9(9) }

setAddStripeMode -reset
setAddStripeMode -stacked_via_bottom_layer Metal1 -stacked_via_top_layer Metal9
addStripe -nets {VDD VSS} -layer Metal9 -direction horizontal -width 2.0 -spacing 1.5 -set_to_set_distance 60 -start_from bottom -start_offset 30 -stop_offset 20
addStripe -nets {VDD VSS} -layer Metal8 -direction vertical -width 2.0 -spacing 1.5 -set_to_set_distance 60 -start_from left -start_offset 30 -stop_offset 20
verify_drc -limit 99999 -report reports/03_powerplan/verify_drc.rpt
verifyConnectivity -net {VDD VSS} -error 99999 -report reports/03_powerplan/verifyConnectivity.rpt
saveDesign data/03_powerplan/03_powerplan.enc

# Step 04: Placement & Pre-CTS Opt
puts "=== STEP 04: PLACE & PRE-CTS OPT ==="
setDesignMode -process 45
setDesignMode -bottomRoutingLayer Metal1 -topRoutingLayer Metal9
setAnalysisMode -analysisType onChipVariation -cppr both
setOptMode -addInstancePrefix "PRECTS_" -addNetPrefix "PRECTS_NET_" -powerEffort none
setTieHiLoMode -maxFanout 2 -honorDontTouch true -honorDontUse true -prefix "PRECTS_TIE_" -cell {TIEHI TIELO}
setNanoRouteMode -routeWithTimingDriven true

group_path -name reg2reg -from [all_registers] -to [all_registers]
group_path -name in2reg  -from [all_inputs]    -to [all_registers]
group_path -name reg2out -from [all_registers] -to [all_outputs]
group_path -name in2out  -from [all_inputs]    -to [all_outputs]
setPathGroupOptions reg2reg -effortLevel high
setPathGroupOptions in2reg  -effortLevel low
setPathGroupOptions reg2out -effortLevel low
setPathGroupOptions in2out  -effortLevel low

setDontUse *X20 true
setDontUse *DLY* true
place_opt_design -out_dir reports/04_placeopt -prefix placeopt
addTieHiLo -cell {TIEHI TIELO} -prefix PRECTS_TIE_
saveDesign data/04_placeopt/04_placeopt.enc

# Step 05: Clock Tree Synthesis (CCOpt)
puts "=== STEP 05: CLOCK TREE SYNTHESIS ==="
set_ccopt_property buffer_cells {CLKBUFX12 CLKBUFX16 CLKBUFX6 CLKBUFX8}
set_ccopt_property use_inverters false
set_ccopt_property max_fanout 16
set_ccopt_property target_skew 120ps
set_ccopt_property target_max_trans 200ps
set_ccopt_property target_insertion_delay auto

add_ndr -width {Metal1 0.12 Metal2 0.14 Metal3 0.14 Metal4 0.14 Metal5 0.14 Metal6 0.14 Metal7 0.14 Metal8 0.14 Metal9 0.14} -spacing {Metal1 0.12 Metal2 0.14 Metal3 0.14 Metal4 0.14 Metal5 0.14 Metal6 0.14 Metal7 0.14 Metal8 0.14 Metal9 0.14} -name cts_2w2s
create_route_type -name cts_route -non_default_rule cts_2w2s -bottom_preferred_layer Metal5 -top_preferred_layer Metal8
set_ccopt_property route_type cts_route -net_type trunk
set_ccopt_property route_type cts_route -net_type top

delete_ccopt_clock_tree_spec
create_ccopt_clock_tree_spec -file ./${design}.ccopt_spec.tcl
source ./${design}.ccopt_spec.tcl
set_ccopt_property use_estimated_routes_during_final_implementation false
ccopt_design -cts -prefix ccopt -outDir reports/05_clock

set_interactive_constraint_modes [all_constraint_modes -active]
set_propagated_clock [all_clocks]
set_clock_uncertainty -setup 0.15 [all_clocks]
set_clock_uncertainty -hold  0.05 [all_clocks]
set_interactive_constraint_modes {}

report_ccopt_clock_trees > reports/05_clock/clock_trees.rpt
report_ccopt_skew_groups > reports/05_clock/skew_groups.rpt
saveDesign data/05_clock/05_clock.enc

# Step 06: Post-CTS Optimization (Setup + Hold + DRV)
puts "=== STEP 06: POST-CTS OPT ==="
setOptMode -addInstancePrefix "POSTCTS_" -addNetPrefix "POSTCTS_NET_"
setDontUse *DLY* false
optDesign -postCTS -setup -hold -drv -outDir reports/06_clockopt -prefix clockopt
saveDesign data/06_clockopt/06_clockopt.enc

# Step 07: Detail Routing (NanoRoute)
puts "=== STEP 07: DETAIL ROUTING ==="
setNanoRouteMode -routeWithTimingDriven true
setNanoRouteMode -routeWithSiDriven true
setNanoRouteMode -drouteUseMultiCutViaEffort medium
setNanoRouteMode -drouteFixAntenna true -routeInsertAntennaDiode true
setNanoRouteMode -routeAntennaCellName "ANTENNA"
routeDesign -globalDetail
saveDesign data/07_route/07_route.enc

# Step 08: Post-Route Optimization (Setup + Hold + DRV)
puts "=== STEP 08: POST-ROUTE OPT ==="
setExtractRCMode -engine postRoute -effortLevel medium
setOptMode -addInstancePrefix "POSTROUTE_" -addNetPrefix "POSTROUTE_NET_"
optDesign -postRoute -setup -hold -drv -outDir reports/08_routeopt -prefix routeopt
saveDesign data/08_routeopt/08_routeopt.enc

# Step 09: Chip Finish, Signoff Verification & Exports (2 SPEFs + GDS)
puts "=== STEP 09: CHIP FINISH & SIGNOFF ==="
setFillerMode -fitGap true -add_fillers_with_drc true
setFillerMode -core {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1} -corePrefix "FILLER_"
addFiller

setExtractRCMode -engine postRoute -effortLevel medium
extractRC

timeDesign -postRoute -outDir reports/09_chipfinish/setup_summary -prefix final_setup
timeDesign -postRoute -hold -outDir reports/09_chipfinish/hold_summary -prefix final_hold

setAnalysisMode -checkType setup
report_timing -max_paths 20 -check_type setup > reports/09_chipfinish/timing_setup.rpt
setAnalysisMode -checkType hold
report_timing -max_paths 20 -check_type hold  > reports/09_chipfinish/timing_hold.rpt
report_area     > reports/09_chipfinish/area.rpt
reportGateCount > reports/09_chipfinish/gate_count.rpt
report_power    > reports/09_chipfinish/power.rpt
summaryReport -noHtml -outfile reports/09_chipfinish/design_summary.rpt

verify_drc -limit 99999 -report reports/09_chipfinish/verify_drc.rpt
verifyConnectivity -error 99999 -report reports/09_chipfinish/verifyConnectivity.rpt
checkPlace > reports/09_chipfinish/checkPlace.rpt

saveDesign data/09_chipfinish/09_chipfinish.enc
defOut -floorplan -netlist -routing data/09_chipfinish/${design}.def.gz
set phyonly_ref [lsort -u [dbGet [dbGet top.insts.isPhysOnly 1 -p].cell.name]]
if {[llength $phyonly_ref] > 0 && $phyonly_ref ne "0x0"} {
    saveNetlist -excludeCellInst $phyonly_ref data/09_chipfinish/${design}.postroute.v
} else {
    saveNetlist data/09_chipfinish/${design}.postroute.v
}
rcOut -rc_corner rc_worst -spef data/09_chipfinish/${design}.rc_worst.spef.gz
rcOut -rc_corner rc_best  -spef data/09_chipfinish/${design}.rc_best.spef.gz
streamOut data/09_chipfinish/${design}.gds -units 2000 -mode ALL

puts "=== ALL 9 INNOVUS STEPS COMPLETED ==="
exit
