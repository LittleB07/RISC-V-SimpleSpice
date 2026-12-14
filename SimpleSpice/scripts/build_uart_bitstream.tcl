# vivado -mode batch -source scripts/build_uart_bitstream.tcl
set root [file normalize [file join [file dirname [info script]] ..]]
if {[info exists ::env(CPU_ROOT)] && $::env(CPU_ROOT) ne ""} {
    set cpu_root [file join $root $::env(CPU_ROOT)]
} elseif {[file isdirectory [file join $root .. Project5 Project5.srcs sources_1 new]]} {
    set cpu_root [file join $root .. Project5]
} elseif {[file isdirectory [file join $root .. RISCV_CPU.srcs sources_1 new]]} {
    set cpu_root [file join $root ..]
} else {
    set cpu_root [file join $root .. RISC-V-SimpleSpice]
}
if {[file isdirectory [file join $cpu_root Project5.srcs sources_1 new]]} {
    set cpu_rtl [file normalize [file join $cpu_root Project5.srcs sources_1 new]]
} else {
    set cpu_rtl [file normalize [file join $cpu_root RISCV_CPU.srcs sources_1 new]]
}
set out [file join $root build uart_spice]
file mkdir $out
cd $out
# mem_inst_ram uses this basename as initial power-on image.
file copy -force [file join $root software simple_spice_riscvtest.txt] riscvtest.txt
foreach src [lsort [glob -directory $cpu_rtl *.v]] {
    set base [file tail $src]
    if {$base ne "top.v" && $base ne "mem_inst.v"} {read_verilog $src}
}
read_verilog [lsort [glob -directory [file join $root rtl] *.v]]
read_xdc [file join $root constrs basys3_uart_spice.xdc]
synth_design -top top_uart_spice -part xc7a35tcpg236-1 -flatten_hierarchy rebuilt -retiming
opt_design
place_design -directive Explore
phys_opt_design -directive AggressiveExplore
route_design -directive Explore
write_checkpoint -force routed.dcp
report_timing_summary -file routed_timing.rpt
report_utilization -file utilization.rpt
set setup [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set hold [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
puts "UART_TIMING WNS=$setup WHS=$hold"
if {$setup < 0 || $hold < 0} {error "Timing closure required before bitstream generation"}
write_bitstream -force top_uart_spice.bit
