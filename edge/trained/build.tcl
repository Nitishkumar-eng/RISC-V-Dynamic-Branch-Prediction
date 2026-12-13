if {$argc != 2} {error "Expected FPGA part and board XDC"}
lassign $argv part xdc
foreach file {iris iris_scores iris_labels} {
    if {![file exists build/$file.hex]} {error "Run make trained first"}
}
read_verilog -sv [glob rtl/*.sv edge/ip/*.sv edge/*.sv edge/trained/board.sv]
read_xdc $xdc
synth_design -top edge_demo -part $part
if {![llength [get_clocks -quiet]]} {error "Board clock constraint missing"}
opt_design
place_design
route_design
report_timing_summary -file build/timing.rpt
report_utilization -file build/utilization.rpt
foreach corner {min max} {
    set path [get_timing_paths -delay_type $corner -max_paths 1]
    if {![llength $path] || [get_property SLACK $path]<0} {error "Check $corner timing"}
}
write_checkpoint -force build/edge_demo.dcp
write_bitstream -force build/edge_demo.bit
