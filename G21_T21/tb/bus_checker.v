
`timescale 1ns/1ps
`default_nettype none

module bus_checker (
    input  wire        clk,
    input  wire        rst,
    input  wire        req,
    input  wire        we,
    input  wire [15:0] addr,
    input  wire [15:0] wdata,
    input  wire [15:0] rdata,
    input  wire        ready,
    input  wire [1:0]  be,
    output reg  [31:0] error_count
);

    reg waiting;
    reg saved_we;
    reg [15:0] saved_addr;
    reg [15:0] saved_wdata;
    reg [1:0] saved_be;

    reg [31:0] errors_this_cycle;

    always @(posedge clk) begin
        if (rst) begin
            waiting          <= 1'b0;
            saved_we         <= 1'b0;
            saved_addr       <= 16'b0;
            saved_wdata      <= 16'b0;
            saved_be         <= 2'b0;
            error_count      <= 32'b0;
            errors_this_cycle = 32'b0;
        end
        else begin
            errors_this_cycle = 32'b0;

            // Check request and ready are known values.
            if ((req !== 1'b0) && (req !== 1'b1))
                errors_this_cycle = errors_this_cycle + 1'b1;

            if ((ready !== 1'b0) && (ready !== 1'b1))
                errors_this_cycle = errors_this_cycle + 1'b1;

            if (req === 1'b1) begin

                // Check bus control and address signals.
                if ((we !== 1'b0) && (we !== 1'b1))
                    errors_this_cycle = errors_this_cycle + 1'b1;

                if ((^addr) === 1'bx)
                    errors_this_cycle = errors_this_cycle + 1'b1;

                if ((^be) === 1'bx)
                    errors_this_cycle = errors_this_cycle + 1'b1;

                if (we === 1'b1) begin
                    if ((^wdata) === 1'bx)
                        errors_this_cycle = errors_this_cycle + 1'b1;
                end

                // Check read data when a read is accepted.
                if ((we === 1'b0) && (ready === 1'b1)) begin
                    if ((^rdata) === 1'bx)
                        errors_this_cycle = errors_this_cycle + 1'b1;
                end
            end

            // Check a request that is waiting for ready.
            if (waiting) begin
                if (req !== 1'b1) begin
                    errors_this_cycle = errors_this_cycle + 1'b1;
                    waiting <= 1'b0;
                end
                else begin
                    if ((we !== saved_we) ||
                        (addr !== saved_addr) ||
                        (be !== saved_be) ||
                        ((saved_we === 1'b1) &&
                         (wdata !== saved_wdata))) begin
                        errors_this_cycle =
                            errors_this_cycle + 1'b1;
                    end

                    if (ready === 1'b1)
                        waiting <= 1'b0;
                end
            end
            else if ((req === 1'b1) && (ready === 1'b0)) begin
                waiting     <= 1'b1;
                saved_we    <= we;
                saved_addr  <= addr;
                saved_wdata <= wdata;
                saved_be    <= be;
            end

            // Add all errors detected in this clock cycle.
            error_count <= error_count + errors_this_cycle;
        end
    end

endmodule

`default_nettype wire
