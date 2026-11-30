`default_nettype none
`include "rv16_defs.vh"
module uart_tx (
    input wire clk, rst,
    input wire [15:0] div,
    input wire [7:0] data,
    input wire start,
    output wire busy,
    output reg tx
);
    reg [7:0] sh;
    reg [3:0] nbits;
    reg [15:0] cnt;
    wire [15:0] bit_div = (div < 16'd4) ? 16'd4 : div;

    assign busy = (nbits != 4'd0);

    always @(posedge clk) begin
        if (rst) begin
            tx    <= 1'b1;
            nbits <= 4'd0;
            cnt   <= 16'd0;
            sh    <= 8'hFF;
        end else if (nbits == 4'd0) begin
            tx <= 1'b1;
            cnt <= 16'd0;
            if (start) begin
                sh    <= data;
                tx    <= 1'b0;
                nbits <= 4'd10;
                cnt   <= bit_div - 16'd1;
            end
        end else if (cnt != 16'd0) begin
            cnt <= cnt - 16'd1;
        end else if (nbits == 4'd1) begin
            tx    <= 1'b1;
            nbits <= 4'd0;
            cnt   <= 16'd0;
        end else begin
            sh    <= {1'b1, sh[7:1]};
            tx    <= sh[0];
            nbits <= nbits - 4'd1;
            cnt   <= bit_div - 16'd1;
        end
    end
endmodule
`default_nettype wire
