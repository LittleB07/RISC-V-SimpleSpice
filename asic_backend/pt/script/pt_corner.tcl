##=======================================================================
##  Project     : RISC-V FPU CPU (datapath)
##  FileName    : pt_corner.tcl
##  Function    : PrimeTime Pre-Layout STA for a given PVT corner
##  Expects     : CORNER_NAME, LIB_FILE (set by wrapper script)
##=======================================================================

set TOP_DESIGN      "datapath"
set DC_DIR          "../../cpu_dc"
set LIB_DIR         "$DC_DIR/lib"
set NETLIST_DIR     "$DC_DIR/mapped"
set REPORT_DIR      "../report/$CORNER_NAME"

file mkdir $REPORT_DIR

# 1. Library Setup
set search_path     [list "." $LIB_DIR $NETLIST_DIR]
set link_path       [list "*" "$LIB_DIR/$LIB_FILE"]

# 2. Read Gate-Level Netlist & Link
read_verilog "$NETLIST_DIR/${TOP_DESIGN}.v"
current_design $TOP_DESIGN
link_design

# 3. Read SDC Constraints (exported from DC)
read_sdc -echo "$NETLIST_DIR/${TOP_DESIGN}.sdc"

# 4. Run Full Timing Update
update_timing -full

# 5. Generate Sign-off Style STA Reports
check_timing -verbose                                        > $REPORT_DIR/check_timing.rpt
report_clock -attributes -skew                               > $REPORT_DIR/clock_summary.rpt
report_analysis_coverage                                     > $REPORT_DIR/analysis_coverage.rpt
report_qor                                                   > $REPORT_DIR/qor.rpt
report_constraint -all_violators                             > $REPORT_DIR/all_violators.rpt

report_timing -delay_type max -max_paths 20 -nworst 1 \
    -transition_time -capacitance -input_pins -nets -nosplit > $REPORT_DIR/setup_max.rpt

report_timing -delay_type min -max_paths 20 -nworst 1 \
    -transition_time -capacitance -input_pins -nets -nosplit > $REPORT_DIR/hold_min.rpt

puts "================================================================"
puts "INFO: PrimeTime STA finished for corner: $CORNER_NAME ($LIB_FILE)"
puts "INFO: Reports written to $REPORT_DIR"
puts "================================================================"
exit
