##=======================================================================
##  Project     : RISC-V FPU CPU (datapath)
##  FileName    : constraint.tcl
##  Function    : Timing, DRC & environment constraints
##=======================================================================

# 1. Clock & Timing Budget (Round 1 baseline: 10 ns = 100 MHz, matching FPGA)
set CLK_PERIOD          10.0
set CLOCK_UNCERTAINTY   0.2
set INPUT_DELAY_MAX     1.0
set OUTPUT_DELAY_MAX    1.0

set clock_ports   [get_ports [list clk]]
set input_ports   [remove_from_collection [all_inputs] $clock_ports]
set output_ports  [all_outputs]

# 2. Operating Environment
set_wire_load_mode top

set REF_DRIVE_CELL  BUFHSV4
set_driving_cell -lib_cell $REF_DRIVE_CELL $input_ports
set_drive 0 $clock_ports

# Output capacitive load (pF)
set_load 0.05 $output_ports

# 3. Design Rule Constraints (DRC)
set_max_transition 0.2 [current_design]
set_max_fanout     16  [current_design]

# 4. Clock Definition
create_clock -name clk -period $CLK_PERIOD [get_ports clk]
set_dont_touch_network [get_clocks clk]
set_ideal_network -no_propagate [get_ports clk]
set_clock_uncertainty $CLOCK_UNCERTAINTY [get_clocks clk]

# 5. I/O Timing Constraints (external IMEM / DMEM bus & reset)
set_input_delay  $INPUT_DELAY_MAX  -clock clk -max $input_ports
set_output_delay $OUTPUT_DELAY_MAX -clock clk -max $output_ports

# 6. Area Optimization Goal
set_max_area 0
