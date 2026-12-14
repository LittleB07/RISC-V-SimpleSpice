# Create a self-contained Vivado 2019.1 GUI project for SimpleSpice Plan B (Basys3).
set script_dir [file normalize [file dirname [info script]]]
set spice_root [file normalize [file join $script_dir ..]]
set repo_root  [file normalize [file join $spice_root ..]]
set cpu_rtl    [file normalize [file join $repo_root Project5 Project5.srcs sources_1 new]]
set proj_dir   [file normalize [file join $repo_root SimpleSpice_Vivado]]
set proj_name  "SimpleSpice_PlanB"

file mkdir $proj_dir
# Provide default power-on IMEM image for mem_inst_ram ($readmemh("riscvtest.txt", RAM))
set init_mem [file join $proj_dir riscvtest.txt]
file copy -force [file join $spice_root software simple_spice_riscvtest.txt] $init_mem

create_project -force $proj_name $proj_dir -part xc7a35tcpg236-1

# Add untouched CPU core RTL (excluding legacy top.v and read-only mem_inst.v)
set rtl_files {}
foreach src [lsort [glob -directory $cpu_rtl *.v]] {
    set base [file tail $src]
    if {$base ne "top.v" && $base ne "mem_inst.v"} {
        lappend rtl_files $src
    }
}
# Add Plan B UART bridge, writable mem_inst_ram, and decimal-point spice_display
foreach src [lsort [glob -directory [file join $spice_root rtl] *.v]] {
    lappend rtl_files $src
}

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset sources_1 [list $init_mem]
set_property file_type {Memory Initialization Files} [get_files $init_mem]

# Add Basys3 constraints (includes dp -> V7)
add_files -norecurse -fileset constrs_1 [list [file join $spice_root constrs basys3_uart_spice.xdc]]

# Add UART wire-level testbench to sim_1
add_files -norecurse -fileset sim_1 [list [file join $spice_root sim tb_uart_spice.sv]]

set_property top top_uart_spice [get_filesets sources_1]
set_property top tb_uart_spice  [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# Configure 100 MHz timing-closure strategies matching build_uart_bitstream.tcl
set_property -name {STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY} -value {rebuilt} -objects [get_runs synth_1]
set_property -name {STEPS.SYNTH_DESIGN.ARGS.MORE OPTIONS} -value {-retiming} -objects [get_runs synth_1]
set_property -name {STEPS.PLACE_DESIGN.ARGS.DIRECTIVE} -value {Explore} -objects [get_runs impl_1]
set_property -name {STEPS.PHYS_OPT_DESIGN.IS_ENABLED} -value {true} -objects [get_runs impl_1]
set_property -name {STEPS.PHYS_OPT_DESIGN.ARGS.DIRECTIVE} -value {AggressiveExplore} -objects [get_runs impl_1]
set_property -name {STEPS.ROUTE_DESIGN.ARGS.DIRECTIVE} -value {Explore} -objects [get_runs impl_1]

puts "PROJECT_CREATED [file join $proj_dir ${proj_name}.xpr]"
puts "TOP_MODULE [get_property top [get_filesets sources_1]]"
puts "PART [get_property part [current_project]]"
puts "SOURCE_COUNT [llength [get_files -of_objects [get_filesets sources_1]]]"
puts "CONSTR_COUNT [llength [get_files -of_objects [get_filesets constrs_1]]]"
close_project
