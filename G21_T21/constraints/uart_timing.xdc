# UART is an internal SoC peripheral, not an FPGA top-level pin module.
# Apply this clock constraint at the integrating FPGA top (50 MHz).
create_clock -name sys_clk -period 20.000 [get_ports clk]
# No PACKAGE_PIN / IOSTANDARD constraints belong here: uart.rx/tx are
# internal SoC signals. G24 must constrain the board-level UART pins.
