##=======================================================================
##  Project     : RISC-V FPU CPU (datapath)
##  FileName    : 1_compile.tcl
##  Function    : Read RTL, apply constraints, and run compile_ultra
##=======================================================================

set_svf ${MAPPED_DIR}/${TOP_DESIGN}.svf

# 1. Read all 25 Verilog RTL files
set VERILOG_FILES [list \
    $SOURCE_DIR/datapath.v \
    $SOURCE_DIR/ALU.v \
    $SOURCE_DIR/BTB.v \
    $SOURCE_DIR/control_unit.v \
    $SOURCE_DIR/divider.v \
    $SOURCE_DIR/extend.v \
    $SOURCE_DIR/fp_addsub.v \
    $SOURCE_DIR/fp_div.v \
    $SOURCE_DIR/fp_mul.v \
    $SOURCE_DIR/fp_round_pack.v \
    $SOURCE_DIR/hazard.v \
    $SOURCE_DIR/mux4.v \
    $SOURCE_DIR/mux_2.v \
    $SOURCE_DIR/readdata_control.v \
    $SOURCE_DIR/reg1.v \
    $SOURCE_DIR/reg1_stall.v \
    $SOURCE_DIR/reg2.v \
    $SOURCE_DIR/reg2_stall.v \
    $SOURCE_DIR/reg3.v \
    $SOURCE_DIR/reg3_stall.v \
    $SOURCE_DIR/reg5.v \
    $SOURCE_DIR/reg5_stall.v \
    $SOURCE_DIR/reg32.v \
    $SOURCE_DIR/reg32_stall.v \
    $SOURCE_DIR/reg_file.v \
]

analyze -format verilog -lib DEFAULT $VERILOG_FILES
elaborate $TOP_DESIGN -lib DEFAULT
current_design $TOP_DESIGN
uniquify

link > $REPORT_DIR/${TOP_DESIGN}_READ.link
check_design > $REPORT_DIR/${TOP_DESIGN}_READ.chk_design

# Save unmapped database
write -format ddc -hierarchy -output $UNMAPPED_DIR/${TOP_DESIGN}.ddc

# 2. Apply Constraints
current_design $TOP_DESIGN
source -echo $SCRIPT_DIR/constraint.tcl

# 3. Compile Settings
set_fix_multiple_port_nets -all -buffer_constants
set_cost_priority -delay
set_host_options -max_cores 4

# 4. Synthesis
set startTime [clock seconds]
puts "INFO: Synthesis start time: [clock format $startTime -format %H:%M:%S]"

check_design > $REPORT_DIR/${TOP_DESIGN}_compile.chk_design

compile_ultra -timing_high_effort_script -no_autoungroup
optimize_netlist -area

set endTime [clock seconds]
set runTime [expr {$endTime - $startTime}]
puts "INFO: Synthesis end time:   [clock format $endTime -format %H:%M:%S]"
puts "INFO: Total compile time:   [clock format $runTime -format %M:%S]"
