open_project ./ddr3_project/ddr3_project.xpr
reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1

if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    error "Synthesis failed"
}

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    error "Implementation/bitstream failed"
}

open_run impl_1
puts "TIMING SUMMARY:"
report_timing_summary -delay_type min_max -max_paths 5 -no_header -quiet

puts "BUILD_OK"
