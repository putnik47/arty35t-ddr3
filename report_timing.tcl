open_project ./ddr3_project/ddr3_project.xpr
open_run impl_1
report_timing_summary -delay_type min_max -max_paths 5 -file timing_summary.rpt
puts "REPORT_OK"
