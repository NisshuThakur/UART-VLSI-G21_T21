# G21 — T21 UART (Universal Asynchronous Receiver/Transmitter)

**Group:** G21 (Group 21)  
**Assigned task:** Task 21 — UART  
**Interfaces with:** T15 (slave 2), T20 (interrupt sources 0 and 1), and T02 (reuses `uart_rx` for the boot loader)

## Team Members

| Name | Roll Number |
|---|---:|
| Nishant Gaur | 2501012065 |
| Rajesh | 250102082 |
| Pushpendra Kurrey | 250102078 |
| Anupam Jagdev | 250102016 |
| Sathwik Azmeera | 250102024 |

## 1. Deliverables and File Organization

The Task 21 handbook specifies these design modules and testbenches:

- `uart.v` — bus/register interface, TX and RX FIFO control, status flags, and interrupts.
- `uart_tx.v` — 8N1 serial transmitter with programmable bit timing.
- `uart_rx.v` — synchronized serial receiver with programmable bit timing.
- Testbench files — self-checking verification of the UART modules and peripheral behavior.

The project screenshots also show the simulation waveform configuration (`tb_uart_behav.wcfg`) and the testbench run (`tb_uart`). The synthesis screenshots show the `uart` design hierarchy with `uart_rx` and `uart_tx` instances.

## 2. Interface Summary

The UART is a memory-mapped slave peripheral with asynchronous serial input/output and two interrupt outputs.

| Signal | Description |
|---|---|
| `clk`, `rst` | Clock and reset |
| `req`, `we` | Slave request and write enable |
| `addr`, `wdata`, `be` | Address, write data, and byte-enable inputs |
| `rdata`, `ready` | Read data and ready response |
| `rx` | Raw asynchronous serial receive input |
| `tx` | Registered serial transmit output |
| `irq_rx`, `irq_tx` | RX and TX interrupt outputs |

The slave interface is zero-wait-state: `ready = req`.


## 3. Functional Design

### UART frame format

- 1 start bit (`0`)
- 8 data bits, sent least-significant bit first
- 1 stop bit (`1`)
- No parity (8N1)
- Idle serial line is high

Each bit lasts `div` clock cycles. The handbook's nominal example is `div = 434` at a 50 MHz clock for 115,200 baud. Divisors below 4 are treated as 4.

### Transmitter (`uart_tx`)

When `start` is asserted while `busy = 0`, the transmitter latches the input byte and sends the start bit, eight data bits (LSB first), and stop bit. `busy` remains asserted through the stop bit and is deasserted when the frame is complete.

### Receiver (`uart_rx`)

The RX pin is passed through a two-flop synchronizer. A falling edge starts reception. The start bit is rechecked around `div/2` cycles; if it has returned high, the event is treated as a short-start glitch and reception is aborted. Data bits are sampled at their bit centers. A low stop bit generates a one-cycle `frame_err` pulse and no valid byte; a valid frame generates a one-cycle `valid` pulse with the received byte.

### UART peripheral and FIFOs

- Independent four-entry TX and RX FIFOs.
- Writing `DATA` pushes a byte into the TX FIFO; writes are ignored when the FIFO is full.
- Reading `DATA` pops the RX FIFO only on a completed read. An empty RX FIFO returns `0`.
- If a byte arrives while the RX FIFO is full, that byte is dropped and `RX_OVERRUN` is set.
- RX and TX interrupts are level conditions gated by the corresponding control enable bits.

## 4. Register Map

The UART is assigned to slave 2 at base address `0x8100`.

| Address | Register | Access | Fields / behavior |
|---:|---|---|---|
| `0x8100` | `DATA` | RW | Write: push bits 7:0 into TX FIFO. Read: pop RX FIFO and return `{8'h00, byte}`; returns zero if empty. |
| `0x8102` | `STATUS` | R/W1C | Bit 0 `TX_FULL`; bit 1 `TX_EMPTY` (FIFO empty and transmitter idle); bit 2 `RX_VALID`; bit 3 `RX_FULL` (read-only); bit 4 `RX_OVERRUN`; bit 5 `FRAME_ERR`. Error bits are cleared by writing 1 (W1C). |
| `0x8104` | `BAUDDIV` | RW | Cycles per bit; reset value 434; values below 4 behave as 4. |
| `0x8106` | `CTRL` | RW | Bit 0 `RX_IE`; bit 1 `TX_IE`; reset value 0. |

### Interrupt behavior

- `irq_rx = RX_VALID & CTRL.RX_IE`
- `irq_tx = TX_EMPTY & CTRL.TX_IE`

## 5. Verification and Simulation

Behavioral simulation was run in XSim using `tb_uart`. The captured Tcl console output shows all seven labelled checks, a final **PASS**, and `$finish` at **990 µs**.

| Test ID | Test shown in simulation log |
|---|---|
| T21-1 | UART TX frame timing |
| T21-2 | UART RX nominal, faster and slower |
| T21-3 | Frame error and short-start glitch |
| T21-4 | 16-byte TX-to-RX loopback |
| T21-5 | FIFO flags, overrun and W1C |
| T21-6 | DATA read pop-once and FIFO order |
| T21-7 | IRQ enable and disable |

The handbook's required tests specify bit-exact TX frames for `0x00`, `0xFF`, `0x55`, and `0xA3` checked at bit centers with divisors 4 and 434; RX of the same bytes at nominal, 3% faster, and 3% slower timing; invalid stop-bit and short-start tests; 16-byte loopback; and FIFO/status/overrun/W1C checks. The captured simulation log labels the checks as above and ends with PASS.

The supplied waveform screenshot is from the UART behavioral testbench and shows the bus activity, RX/TX activity, register signals, and simulation timeline. The console screenshot provides the test labels and PASS result.

## 6. Synthesis and Timing (50 MHz)

The screenshots show a `sys_clk` constraint of **50 MHz** with a **20.000 ns** period.

### Resource utilization

| Resource | Used | Available | Utilization |
|---|---:|---:|---:|
| CLB LUTs | 192 | 230,400 | 0.08% |
| CLB Registers / FFs | 119 | 460,800 | 0.03% |
| Bonded IOBs | 59 | 360 | 16.39% |
| BUFGCE | 1 | — | — |

The utilization hierarchy screenshot shows 192 CLB LUTs and 119 CLB registers for the `uart` top, with `uart_rx` using 89 LUTs / 42 registers and `uart_tx` using 52 LUTs / 29 registers. The CLB logic view shows 176 LUTs as logic and 35 leaf cells in the displayed breakdown. The screenshots do not show a separate BRAM or DSP utilization count in the summary table.

### Timing summary

| Timing metric | Reported value |
|---|---:|
| Clock period | 20.000 ns |
| Clock frequency | 50.000 MHz |
| Setup WNS (Worst Negative Slack) | **+18.363 ns** |
| Setup TNS | 0.000 ns |
| Setup failing endpoints | 0 / 262 |
| Hold WHS (Worst Hold Slack) | **−0.088 ns** |
| Hold THS (Total Hold Slack) | **−8.326 ns** |
| Hold failing endpoints | **145 / 262** |
| Worst pulse-width slack | +9.468 ns |
| Pulse-width failing endpoints | 0 / 152 |

**Timing interpretation:** Setup checks have positive slack and no failing endpoints, but the report explicitly states **“Timing constraints are not met”** because hold timing fails. This synthesis/timing result must not be described as timing closure. The detailed startpoint/endpoint path is not legible or present in the supplied screenshots, so no specific critical path is claimed.

## 7. Known Limitations and Submission Notes

- The screenshots document behavioral simulation and synthesis/timing reports; they do not provide a board-level pin mapping or a physical FPGA demonstration.
- Hold timing has a reported violation (WHS −0.088 ns and THS −8.326 ns, with 145 failing endpoints). This needs investigation before claiming that all timing requirements are met.
- The exact detailed hold-path startpoint and endpoint were not captured in the supplied screenshots.
- The final submitted RTL/testbench should match the versions used to produce the simulation PASS and synthesis screenshots.
