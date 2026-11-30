# arty35t-ddr3

[English](README.md) | **Русский**

Bring-up DDR3L (MT41K128M16, 256 МБ) на **Arty A7-35T** через Xilinx MIG 7-series. Проверка — встроенный в MIG самопроверяющий генератор трафика (`example_top`), результат выводится по UART.

- MIG настраивается из `ip/mig.prj` (эталонная конфигурация Digilent: 333 МГц DDR, PHY 4:1, ui_clk 83,33 МГц)
- тактирование MIG: 100 МГц → MMCM → 166,667 МГц (sys_clk) и 200 МГц (clk_ref)

```
vivado -mode batch -source create_project.tcl   # проект + генерация MIG
vivado -mode batch -source build_bitstream.tcl
vivado -mode batch -source program_fpga.tcl -tclargs <путь к .bit>
```
