# Explicit operator action. Downloads to the volatile FPGA configuration only.
set root [file normalize [file join [file dirname [info script]] ..]]
set bit [file join $root build uart_spice top_uart_spice.bit]
if {![file exists $bit]} {error "Build the timing-checked UART bitstream first"}
open_hw
connect_hw_server
set targets [get_hw_targets -quiet]
if {[llength $targets]!=1} {error "Connect exactly one JTAG target: $targets"}
current_hw_target [lindex $targets 0]
open_hw_target
set parts [get_hw_devices -quiet xc7a35t*]
if {[llength $parts]!=1} {error "Expected one xc7a35t: $parts"}
set device [lindex $parts 0]
current_hw_device $device
set_property PROGRAM.FILE $bit $device
program_hw_devices $device
refresh_hw_device $device
puts "UART_SRAM_PROGRAMMED $device $bit"
close_hw_target
disconnect_hw_server
close_hw
