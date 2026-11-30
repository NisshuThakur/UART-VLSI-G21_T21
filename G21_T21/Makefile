IVERILOG ?= iverilog
VVP ?= vvp
INCLUDE = -I include
RTL = rtl/uart.v rtl/uart_tx.v rtl/uart_rx.v

.PHONY: test clean
test:
	$(IVERILOG) -g2005 -Wall $(INCLUDE) -o sim tb/tb_uart.v $(RTL)
	$(VVP) sim
clean:
	rm -f sim tb_uart.vcd
