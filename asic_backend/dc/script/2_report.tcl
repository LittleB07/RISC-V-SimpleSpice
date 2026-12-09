##=======================================================================
##  Project     : RISC-V FPU CPU (datapath)
##  FileName    : 2_report.tcl
##  Function    : Export gate-level netlist, SDC, SDF and PPA reports
##=======================================================================

# 1. Save Gate-Level Netlist & Database
change_names -rules verilog -hierarchy
write -format verilog -hierarchy -output $MAPPED_DIR/${TOP_DESIGN}.v
write_file -format ddc -hierarchy -output $MAPPED_DIR/${TOP_DESIGN}.ddc

# 2. Export Constraints & Timing Delay
write_sdc $MAPPED_DIR/${TOP_DESIGN}.sdc
write_sdf $MAPPED_DIR/${TOP_DESIGN}.sdf

# 3. Generate Reports
report_qor                                   > $REPORT_DIR/${TOP_DESIGN}.qor
report_constraint                            > $REPORT_DIR/${TOP_DESIGN}.constraint
report_constraint -all_violators             > $REPORT_DIR/${TOP_DESIGN}.violation
report_timing -transition_time -nets -input_pins -capacitance -max_paths 20 \
                                             > $REPORT_DIR/${TOP_DESIGN}.timing_max
report_timing -delay_type min -max_paths 20  > $REPORT_DIR/${TOP_DESIGN}.timing_min
all_registers -level_sensitive               > $REPORT_DIR/${TOP_DESIGN}.latches
report_area -hierarchy                       > $REPORT_DIR/${TOP_DESIGN}.area
report_power -hierarchy                      > $REPORT_DIR/${TOP_DESIGN}.pwr
report_resources                             > $REPORT_DIR/${TOP_DESIGN}.resource
