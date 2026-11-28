# Создание проекта в batch-режиме (без GUI): vivado -mode batch -source create_project.tcl
# DDR3-контроллер — это Xilinx MIG (Memory Interface Generator), сконфигурированный
# через официальный эталонный mig.prj от Digilent для ИМЕННО этой платы (Arty A7-35T,
# чип MT41K128M16XX-15E) — https://github.com/Digilent/Arty/blob/master/Resources/Arty_MIG_DDR3/mig.prj
# Сам контроллер — vendor IP, но интеграция идёт полностью через Tcl-скрипты,
# без открытия GUI/Block Design, в том же стиле, что и остальной проект.
#
# Тест памяти — встроенный в MIG self-checking traffic generator
# (example_top.v + example_design/rtl/traffic_gen/*.v), а не наш
# собственный FSM: это верифицированный AMD-код поверх тонкого по
# таймингам native-интерфейса, разумнее переиспользовать, чем
# отлаживать свой с нуля вслепую.

set proj_name "ddr3_project"
set proj_dir  "./$proj_name"

create_project $proj_name $proj_dir -part xc7a35ticsg324-1L -force
set_property board_part digilentinc.com:arty-a7-35:part0:1.1 [current_project] -quiet

# --- MIG 7-series IP, сконфигурированный из эталонного mig.prj ---
create_ip -name mig_7series -vendor xilinx.com -library ip -module_name mig_7series_0
set_property CONFIG.XML_INPUT_FILE [file normalize "./ip/mig.prj"] [get_ips mig_7series_0]
generate_target {instantiation_template} [get_ips mig_7series_0]
generate_target all [get_ips mig_7series_0]

set ip_root [file normalize "$proj_dir/$proj_name.gen/sources_1/ip/mig_7series_0/mig_7series_0"]

# --- example_design (example_top.v + traffic_gen) — верифицированный тестер MIG ---
add_files -norecurse [glob "$ip_root/example_design/rtl/example_top.v"]
add_files -norecurse [glob "$ip_root/example_design/rtl/traffic_gen/*.v"]

# --- наш top-модуль + переиспользуемые reset_gen.v/simpleuart.v ---
add_files -norecurse [glob ./src/*.v]
set_property top ddr3_test_top [current_fileset]

# --- ограничения: наши базовые пины + сгенерированные DDR3-пины из MIG ---
add_files -fileset constrs_1 -norecurse [glob ./constraints/*.xdc]
add_files -fileset constrs_1 -norecurse [glob "$ip_root/user_design/constraints/mig_7series_0.xdc"]

update_compile_order -fileset sources_1

puts "CREATE_PROJECT_OK"
