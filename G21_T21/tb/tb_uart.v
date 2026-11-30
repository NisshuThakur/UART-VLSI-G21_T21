
`timescale 1ns/1ps
`default_nettype none
`include "rv16_defs.vh"

module tb_uart;

    localparam [15:0] A_DATA    = 16'h8100;
    localparam [15:0] A_STATUS = 16'h8102;
    localparam [15:0] A_BAUDDIV= 16'h8104;
    localparam [15:0] A_CTRL   = 16'h8106;

    reg clk = 0;
    reg rst = 1;

    always #5 clk = ~clk;

    reg req = 0;
    reg we = 0;

    reg rx_manual = 1;
    reg loopback_en = 0;

    wire rx;
    wire [15:0] rdata;
    wire ready, tx, irq_rx, irq_tx;

    reg [15:0] addr = 0;
    reg [15:0] wdata = 0;
    reg [1:0] be = 2'b11;

    integer errors = 0;
    integer i;
    
    wire [31:0] bus_error_count;

    reg [7:0] expected [0:15];
    reg [15:0] rd;

    assign rx = loopback_en ? tx : rx_manual;

    uart dut (
        .clk(clk),
        .rst(rst),
        .req(req),
        .we(we),
        .addr(addr),
        .wdata(wdata),
        .be(be),
        .rdata(rdata),
        .ready(ready),
        .rx(rx),
        .tx(tx),
        .irq_rx(irq_rx),
        .irq_tx(irq_tx)
    );
    
        // ------------------------------------------------
    // Bus protocol checker
    // ------------------------------------------------

    bus_checker u_bus_checker (
        .clk(clk),
        .rst(rst),
        .req(req),
        .we(we),
        .addr(addr),
        .wdata(wdata),
        .rdata(rdata),
        .ready(ready),
        .be(be),
        .error_count(bus_error_count)
    );

    // ------------------------------------------------
    // Bus write
    // ------------------------------------------------

    task bus_write;
        input [15:0] a;
        input [15:0] d;
        begin
            @(negedge clk);
            req = 1;
            we = 1;
            addr = a;
            wdata = d;
            be = 2'b11;

            @(posedge clk);
            #1;

            @(negedge clk);
            req = 0;
            we = 0;
        end
    endtask

    // ------------------------------------------------
    // Bus read
    // ------------------------------------------------

    task bus_read;
        input [15:0] a;
        output [15:0] d;
        begin
            @(negedge clk);
            req = 1;
            we = 0;
            addr = a;

            #1;
            d = rdata;

            @(posedge clk);
            #1;

            @(negedge clk);
            req = 0;
        end
    endtask

    // ------------------------------------------------
    // Wait for clock cycles
    // ------------------------------------------------

    task wait_cycles;
        input integer n;
        integer k;
        begin
            for (k = 0; k < n; k = k + 1)
                @(posedge clk);
        end
    endtask

    // ------------------------------------------------
    // Wait until RX FIFO has data
    // ------------------------------------------------

    task wait_rx_valid;
        input integer max_polls;
        output reg found;

        integer p;
        reg [15:0] status_word;

        begin
            found = 0;

            for (p = 0; p < max_polls; p = p + 1) begin
                bus_read(A_STATUS, status_word);

                if (status_word[2]) begin
                    found = 1;
                    p = max_polls;
                end
            end
        end
    endtask

    // ------------------------------------------------
    // Send and check one TX frame
    // ------------------------------------------------

    task check_tx_frame;
        input [7:0] value;
        input integer bit_period;

        integer b;
        integer timeout;

        begin
            bus_write(A_DATA, {8'h00, value});

            timeout = 0;

            while ((tx !== 1'b0) &&
                   (timeout < bit_period * 2)) begin
                @(negedge clk);
                timeout = timeout + 1;
            end

            if (tx !== 1'b0) begin
                errors = errors + 1;
                $display("T21-1 FAIL: TX start bit missing for %h", value);
            end
            else begin

                // Sample start bit near its centre.
                repeat (bit_period / 2)
                    @(negedge clk);

                if (tx !== 1'b0) begin
                    errors = errors + 1;
                    $display("T21-1 FAIL: invalid start bit");
                end

                // Check eight data bits, LSB first.
                for (b = 0; b < 8; b = b + 1) begin
                    repeat (bit_period)
                        @(negedge clk);

                    if (tx !== value[b]) begin
                        errors = errors + 1;
                        $display(
                            "T21-1 FAIL: data bit %0d, got=%b expected=%b",
                            b, tx, value[b]
                        );
                    end
                end

                // Check stop bit.
                repeat (bit_period)
                    @(negedge clk);

                if (tx !== 1'b1) begin
                    errors = errors + 1;
                    $display("T21-1 FAIL: invalid stop bit for %h", value);
                end

                repeat (bit_period)
                    @(negedge clk);
            end
        end
    endtask

    // ------------------------------------------------
    // Drive an external RX frame
    // ------------------------------------------------

    task drive_rx_frame;
        input [7:0] value;
        input stop_value;
        input integer bit_period;

        integer b;

        begin
            // Start bit
            @(negedge clk);
            rx_manual = 0;

            repeat (bit_period)
                @(negedge clk);

            // Data bits, LSB first
            for (b = 0; b < 8; b = b + 1) begin
                rx_manual = value[b];

                repeat (bit_period)
                    @(negedge clk);
            end

            // Stop bit
            rx_manual = stop_value;

            repeat (bit_period)
                @(negedge clk);

            // Return to idle
            rx_manual = 1;

            repeat (bit_period)
                @(negedge clk);
        end
    endtask

    // ------------------------------------------------
    // Check one received external frame
    // ------------------------------------------------

    task check_rx_frame;
        input [7:0] value;
        input integer bit_period;

        reg found;
        reg [15:0] received;

        begin
            drive_rx_frame(value, 1'b1, bit_period);

            wait_rx_valid(1000, found);

            if (!found) begin
                errors = errors + 1;
                $display("T21-2 FAIL: RX timeout for %h", value);
            end
            else begin
                bus_read(A_DATA, received);

                if (received[7:0] !== value) begin
                    errors = errors + 1;
                    $display(
                        "T21-2 FAIL: got=%h expected=%h",
                        received[7:0], value
                    );
                end
            end
        end
    endtask

    // ------------------------------------------------
    // Send and receive one loopback byte
    // ------------------------------------------------

    task loopback_byte;
        input [7:0] value;
        input integer poll_limit;

        output reg [7:0] received;
        output reg ok;

        reg found;
        reg [15:0] data_word;

        begin
            ok = 0;
            received = 0;

            bus_write(A_DATA, {8'h00, value});

            wait_rx_valid(poll_limit, found);

            if (!found) begin
                errors = errors + 1;
                $display("T21-4 FAIL: RX timeout for %h", value);
            end
            else begin
                bus_read(A_DATA, data_word);
                received = data_word[7:0];

                if (received !== value) begin
                    errors = errors + 1;
                    $display(
                        "T21-4 FAIL: got=%h expected=%h",
                        received, value
                    );
                end
                else begin
                    ok = 1;
                end
            end
        end
    endtask

    // ------------------------------------------------
    // Main test sequence
    // ------------------------------------------------

    reg found;
    reg ok;
    reg [7:0] got;
    reg [15:0] status_word;

    initial begin

        $dumpfile("tb_uart.vcd");
        $dumpvars(0, tb_uart);

        rx_manual = 1;
        loopback_en = 0;

        repeat (4)
            @(posedge clk);

        rst = 0;

        // ============================================
        // T21-1: UART TX frame timing
        // ============================================

        $display("T21-1 UART TX frame timing");

        bus_write(A_BAUDDIV, 16'd4);

        check_tx_frame(8'h00, 4);
        check_tx_frame(8'hFF, 4);
        check_tx_frame(8'h55, 4);
        check_tx_frame(8'hA3, 4);

        bus_write(A_BAUDDIV, 16'd434);

        check_tx_frame(8'h00, 434);
        check_tx_frame(8'hFF, 434);
        check_tx_frame(8'h55, 434);
        check_tx_frame(8'hA3, 434);

        // ============================================
        // T21-2: UART RX nominal and baud tolerance
        // ============================================

        $display("T21-2 UART RX nominal, faster and slower");

        bus_write(A_BAUDDIV, 16'd100);

        loopback_en = 0;
        rx_manual = 1;

        // Nominal: 100 clocks per bit.
        check_rx_frame(8'h96, 100);

        // Approximately 3% faster.
        check_rx_frame(8'h3C, 97);

        // Approximately 3% slower.
        check_rx_frame(8'hA5, 103);

        // ============================================
        // T21-3: Glitch rejection and frame error
        // ============================================

        $display("T21-3 Frame error and short-start glitch");

        // Short start pulse: one clock only.
        @(negedge clk);
        rx_manual = 0;

        @(negedge clk);
        rx_manual = 1;

        wait_cycles(120);

        bus_read(A_STATUS, status_word);

        if (status_word[2] || status_word[5]) begin
            errors = errors + 1;
            $display(
                "T21-3 FAIL: short glitch accepted, status=%h",
                status_word
            );
        end

        // Bad frame: stop bit held LOW.
        drive_rx_frame(8'hA6, 1'b0, 100);

        wait_cycles(120);

        bus_read(A_STATUS, status_word);

        if (!status_word[5]) begin
            errors = errors + 1;
            $display("T21-3 FAIL: frame error not detected");
        end

        // Clear FRAME_ERR using W1C.
        bus_write(A_STATUS, 16'h0020);

        bus_read(A_STATUS, status_word);

        if (status_word[5]) begin
            errors = errors + 1;
            $display("T21-3 FAIL: frame error W1C failed");
        end

        // ============================================
        // T21-4: 16-byte TX-to-RX loopback
        // ============================================

        $display("T21-4 16-byte TX-to-RX loopback");

        bus_write(A_BAUDDIV, 16'd434);

        rx_manual = 1;
        loopback_en = 1;

        for (i = 0; i < 16; i = i + 1) begin
            expected[i] = i * 13 + 8'h35;

            loopback_byte(expected[i], 6000, got, ok);
        end

        loopback_en = 0;

        // ============================================
        // T21-5: FIFO flags, overrun and W1C
        // ============================================

        $display("T21-5 FIFO flags, overrun and W1C");

        bus_write(A_BAUDDIV, 16'd100);

        rx_manual = 1;

        // Send five frames without reading the RX FIFO.
        // FIFO depth is four, so the fifth should overrun.
        for (i = 0; i < 5; i = i + 1) begin
            drive_rx_frame(8'h60 + i, 1'b1, 100);
        end

        wait_cycles(20);

        bus_read(A_STATUS, status_word);

        if (!status_word[2] ||
            !status_word[3] ||
            !status_word[4]) begin

            errors = errors + 1;
            $display(
                "T21-5 FAIL: expected RX_VALID, RX_FULL and RX_OVERRUN; status=%h",
                status_word
            );
        end

        // Clear RX_OVERRUN using W1C.
        bus_write(A_STATUS, 16'h0010);

        bus_read(A_STATUS, status_word);

        if (status_word[4]) begin
            errors = errors + 1;
            $display("T21-5 FAIL: RX_OVERRUN W1C failed");
        end

        // ============================================
        // T21-6: DATA read pop-once
        // ============================================

        $display("T21-6 DATA read pop-once and FIFO order");

        for (i = 0; i < 4; i = i + 1) begin

            bus_read(A_DATA, rd);

            if (rd[7:0] !== (8'h60 + i)) begin
                errors = errors + 1;

                $display(
                    "T21-6 FAIL: index=%0d got=%h expected=%h",
                    i, rd[7:0], (8'h60 + i)
                );
            end
        end

        bus_read(A_STATUS, status_word);

        if (status_word[2] !== 1'b0) begin
            errors = errors + 1;
            $display("T21-6 FAIL: RX FIFO not empty");
        end

        // ============================================
        // T21-7: RX and TX interrupt enable/disable
        // ============================================

        $display("T21-7 IRQ enable and disable");

        // RX interrupt.
        drive_rx_frame(8'hC3, 1'b1, 100);

        wait_rx_valid(1000, found);

        if (!found) begin
            errors = errors + 1;
            $display("T21-7 FAIL: RX test frame missing");
        end
        else begin
            bus_write(A_CTRL, 16'h0001);
            wait_cycles(2);

            if (!irq_rx) begin
                errors = errors + 1;
                $display("T21-7 FAIL: RX IRQ did not assert");
            end

            bus_write(A_CTRL, 16'h0000);

            if (irq_rx) begin
                errors = errors + 1;
                $display("T21-7 FAIL: RX IRQ did not disable");
            end

            bus_read(A_DATA, rd);
        end

        // TX empty interrupt.
        bus_write(A_CTRL, 16'h0002);
        wait_cycles(2);

        if (!irq_tx) begin
            errors = errors + 1;
            $display("T21-7 FAIL: TX IRQ did not assert");
        end

        bus_write(A_CTRL, 16'h0000);

        if (irq_tx) begin
            errors = errors + 1;
            $display("T21-7 FAIL: TX IRQ did not disable");
        end

          // ============================================
        // T21-7: BUS CHECKER RESULT
        // ============================================

        // Allow the checker to process the final bus cycle.
        @(posedge clk);
        #1;

        $display("Bus checker error_count = %0d",
                 bus_error_count);

        if (bus_error_count != 0) begin
            errors = errors + 1;
            $display("T21-7 FAIL: bus checker detected errors");
        end
        else begin
            $display("T21-7 PASS: bus checker error_count=0");
        end

        // ============================================
        // FINAL RESULT
        // ============================================

        if (errors == 0)
            $display("PASS");
        else
            $display("FAIL: %0d errors", errors);

        $finish;
        
    end

endmodule

`default_nettype wire
