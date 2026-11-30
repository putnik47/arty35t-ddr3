# arty35t-ddr3

**English** | [Русский](README.ru.md)

DDR3L (MT41K128M16, 256 MB) bring-up on the **Arty A7-35T** using the Xilinx 7-series MIG. The test is the self-checking traffic generator built into MIG (`example_top`); the result is printed over UART.

- MIG is configured from `ip/mig.prj` (the Digilent reference configuration: 333 MHz DDR, 4:1 PHY, ui_clk 83.33 MHz)
- MIG clocking: 100 MHz → MMCM → 166.667 MHz (sys_clk) and 200 MHz (clk_ref)

```
vivado -mode batch -source create_project.tcl   # project + MIG generation
vivado -mode batch -source build_bitstream.tcl
vivado -mode batch -source program_fpga.tcl -tclargs <path to .bit>
```
