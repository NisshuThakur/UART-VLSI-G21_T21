`default_nettype none
`include "rv16_defs.vh"
module uart (
    input wire clk, rst,
    input wire req, we,
    input wire [15:0] addr, wdata,
    input wire [1:0] be,
    output reg [15:0] rdata,
    output wire ready,
    input wire rx,
    output wire tx,
    output wire irq_rx, irq_tx
);
    localparam [15:0] A_DATA=16'h8100, A_STATUS=16'h8102,
                      A_BAUDDIV=16'h8104, A_CTRL=16'h8106;

    reg [7:0] tx_fifo [0:3];
    reg [7:0] rx_fifo [0:3];
    reg [1:0] tx_rd, tx_wr, rx_rd, rx_wr;
    reg [2:0] tx_count, rx_count;
    reg [15:0] bauddiv, ctrl;
    reg rx_overrun, frame_error;

    wire tx_busy;
    wire [7:0] rx_data;
    wire rx_valid, rx_frame_err;
    wire tx_push = req && ready && we && (addr == A_DATA) && be[0] && (tx_count < 3'd4);
    wire rx_pop  = req && ready && !we && (addr == A_DATA) && (rx_count != 3'd0);
    wire tx_launch = !tx_busy && (tx_count != 3'd0);
    wire rx_push = rx_valid && (rx_count < 3'd4);

    assign ready = req;
    assign irq_rx = (rx_count != 3'd0) && ctrl[0];
    assign irq_tx = (tx_count == 3'd0) && !tx_busy && ctrl[1];

    uart_tx u_tx(.clk(clk), .rst(rst), .div(bauddiv),
                 .data(tx_fifo[tx_rd]), .start(tx_launch),
                 .busy(tx_busy), .tx(tx));
    uart_rx u_rx(.clk(clk), .rst(rst), .div(bauddiv), .rx(rx),
                 .data(rx_data), .valid(rx_valid), .frame_err(rx_frame_err));

    always @* begin
        rdata = 16'd0;
        case (addr)
            A_DATA: if (rx_count != 3'd0) rdata = {8'h00, rx_fifo[rx_rd]};
            A_STATUS: begin
                rdata[0] = (tx_count == 3'd4);
                rdata[1] = (tx_count == 3'd0) && !tx_busy;
                rdata[2] = (rx_count != 3'd0);
                rdata[3] = (rx_count == 3'd4);
                rdata[4] = rx_overrun;
                rdata[5] = frame_error;
            end
            A_BAUDDIV: rdata = bauddiv;
            A_CTRL: rdata = ctrl;
            default: rdata = 16'd0;
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            tx_rd <= 2'd0; tx_wr <= 2'd0; tx_count <= 3'd0;
            rx_rd <= 2'd0; rx_wr <= 2'd0; rx_count <= 3'd0;
            bauddiv <= `BAUD_DIV_RESET; ctrl <= 16'd0;
            rx_overrun <= 1'b0; frame_error <= 1'b0;
        end else begin
            if (tx_push) begin
                tx_fifo[tx_wr] <= wdata[7:0];
                tx_wr <= tx_wr + 2'd1;
            end
            if (tx_launch) tx_rd <= tx_rd + 2'd1;
            case ({tx_push,tx_launch})
                2'b10: tx_count <= tx_count + 3'd1;
                2'b01: tx_count <= tx_count - 3'd1;
                default: tx_count <= tx_count;
            endcase

            if (rx_push) begin
                rx_fifo[rx_wr] <= rx_data;
                rx_wr <= rx_wr + 2'd1;
            end else if (rx_valid && (rx_count == 3'd4)) rx_overrun <= 1'b1;
            if (rx_pop) rx_rd <= rx_rd + 2'd1;
            case ({rx_push,rx_pop})
                2'b10: rx_count <= rx_count + 3'd1;
                2'b01: rx_count <= rx_count - 3'd1;
                default: rx_count <= rx_count;
            endcase

            if (rx_frame_err) frame_error <= 1'b1;
            if (req && ready && we) begin
                case (addr)
                    A_STATUS: begin
                        if (be[0] && wdata[4]) rx_overrun <= 1'b0;
                        if (be[0] && wdata[5]) frame_error <= 1'b0;
                    end
                    A_BAUDDIV: begin
                        if (be[0]) bauddiv[7:0] <= wdata[7:0];
                        if (be[1]) bauddiv[15:8] <= wdata[15:8];
                    end
                    A_CTRL: begin
                        if (be[0]) ctrl[7:0] <= wdata[7:0];
                        if (be[1]) ctrl[15:8] <= wdata[15:8];
                    end
                    default: begin end
                endcase
            end
        end
    end
endmodule
`default_nettype wire
