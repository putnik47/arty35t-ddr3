## Базовые пины платы (см. Arty-A7-35-Master.xdc от Digilent)
set_property -dict { PACKAGE_PIN E3  IOSTANDARD LVCMOS33 } [get_ports { CLK100MHZ }]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports { CLK100MHZ }]

set_property -dict { PACKAGE_PIN C2  IOSTANDARD LVCMOS33 } [get_ports { ck_rst }]

set_property -dict { PACKAGE_PIN H5  IOSTANDARD LVCMOS33 } [get_ports { led[0] }]
set_property -dict { PACKAGE_PIN J5  IOSTANDARD LVCMOS33 } [get_ports { led[1] }]
set_property -dict { PACKAGE_PIN T9  IOSTANDARD LVCMOS33 } [get_ports { led[2] }]
set_property -dict { PACKAGE_PIN T10 IOSTANDARD LVCMOS33 } [get_ports { led[3] }]

set_property -dict { PACKAGE_PIN D10 IOSTANDARD LVCMOS33 } [get_ports { uart_rxd_out }]
set_property -dict { PACKAGE_PIN A9  IOSTANDARD LVCMOS33 } [get_ports { uart_txd_in }]

## Тактирование DDR3: sys_clk_i/clk_ref_i — внутренние клоки, порождённые
## нашим MMCM из CLK100MHZ (MIG сконфигурирован с "System Clock: No Buffer",
## т.е. ожидает уже забуференный клок, а не сырой вход с ножки).
create_generated_clock -name clk_ddr_fb  -source [get_pins u_mmcm/CLKIN1] -multiply_by 1  -divide_by 1 [get_pins u_bufg_fb/O]
create_generated_clock -name clk_ddr_sys -source [get_pins u_mmcm/CLKIN1] -multiply_by 10 -divide_by 6 [get_pins u_bufg_sys/O]
create_generated_clock -name clk_ddr_ref -source [get_pins u_mmcm/CLKIN1] -multiply_by 10 -divide_by 5 [get_pins u_bufg_ref/O]

## CDC: init_calib_complete/tg_compare_error синхронизируются вручную
## (2FF) в domain CLK100MHZ — вся иерархия клоков, порождённых от
## sys_clk_i (включая внутренний ui_clk самого MIG), асинхронна CLK100MHZ.
set_clock_groups -asynchronous \
    -group [get_clocks -include_generated_clocks sys_clk_pin] \
    -group [get_clocks -include_generated_clocks clk_ddr_sys]
