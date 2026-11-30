`default_nettype none
`include "rv16_defs.vh"
module uart_rx (
    input wire clk, rst,
    input wire [15:0] div,
    input wire rx,
    output reg [7:0] data,
    output reg valid,
    output reg frame_err
);
    localparam [1:0] S_IDLE=2'd0, S_START=2'd1, S_DATA=2'd2, S_STOP=2'd3;
    reg rx_s1, rx_s2, rx_prev;
    reg [1:0] state;
    reg [15:0] cnt;
    reg [2:0] bit_idx;
    reg [7:0] shift_data;
    wire [15:0] bit_div = (div < 16'd4) ? 16'd4 : div;

    always @(posedge clk) begin
        if (rst) begin
            rx_s1 <= 1'b1; rx_s2 <= 1'b1; rx_prev <= 1'b1;
            state <= S_IDLE; cnt <= 16'd0; bit_idx <= 3'd0;
            shift_data <= 8'd0; data <= 8'd0;
            valid <= 1'b0; frame_err <= 1'b0;
        end else begin
            rx_s1 <= rx;
            rx_s2 <= rx_s1;
            rx_prev <= rx_s2;
            valid <= 1'b0;
            frame_err <= 1'b0;
            case (state)
                S_IDLE: begin
                    if (rx_prev && !rx_s2) begin
                        state <= S_START;
                        cnt <= (bit_div >> 1) - 16'd1;
                    end
                end
                S_START: begin
                    if (cnt != 16'd0) cnt <= cnt - 16'd1;
                    else if (rx_s2) state <= S_IDLE;
                    else begin
                        state <= S_DATA;
                        cnt <= bit_div - 16'd1;
                        bit_idx <= 3'd0;
                    end
                end
                S_DATA: begin
                    if (cnt != 16'd0) cnt <= cnt - 16'd1;
                    else begin
                        shift_data[bit_idx] <= rx_s2;
                        cnt <= bit_div - 16'd1;
                        if (bit_idx == 3'd7) state <= S_STOP;
                        else bit_idx <= bit_idx + 3'd1;
                    end
                end
                S_STOP: begin
                    if (cnt != 16'd0) cnt <= cnt - 16'd1;
                    else begin
                        if (rx_s2) begin
                            data <= shift_data;
                            valid <= 1'b1;
                        end else frame_err <= 1'b1;
                        state <= S_IDLE;
                    end
                end
                default: begin state <= S_IDLE; cnt <= 16'd0; end
            endcase
        end
    end
endmodule
`default_nettype wire
