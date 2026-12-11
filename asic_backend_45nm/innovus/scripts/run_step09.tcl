##############################################################
# Project : RISC-V FPU CPU (datapath) - Innovus Step 09 Only
# Resume  : Restore data/07_route/07_route.enc.dat -> ChipFinish
##############################################################

set design "datapath"
setMultiCpuUsage -localCpu 8

file mkdir data/09_chipfinish reports/09_chipfinish
restoreDesign data/07_route/07_route.enc.dat $design

puts "=== STEP 09: CHIP FINISH & SIGNOFF (FROM 07_ROUTE) ==="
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
catch { report_area > reports/09_chipfinish/area.rpt }
reportGateCount > reports/09_chipfinish/gate_count.rpt
catch { report_power > reports/09_chipfinish/power.rpt }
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

puts "=== STEP 09 COMPLETED ==="
exit
