`timescale 1ns / 1ps

module lora_cmd
#(
    parameter CLK_FREQ   = 50000000,
    parameter BAUD_RATE  = 115200,
    parameter DATA_WIDTH = 8,
    parameter STOP_WIDTH = 1,
    parameter CHACK_TYPE = 0,

    // 关键：字节间隔超时（默认 2s）
    parameter FRAME_TIMEOUT_CYCLES = 100000000
)
(
    input               clk,
    input               reset,
    input               uart_rxd,

    output reg          cmd_start_all,
    output reg          cmd_start_single,
    output reg  [2:0]   cmd_channel,
    output reg          cmd_query,
    output reg          cmd_valid,
    output      [7:0]   rx_data_1
);

    // UART RX
    wire [7:0] rx_data;
    wire       rx_valid;

    assign rx_data_1 = rx_data;
    
    uart_rx #(
        .CLK_FREQ   (CLK_FREQ),
        .BAUD_RATE  (BAUD_RATE),
        .DATA_WIDTH (DATA_WIDTH),
        .STOP_WIDTH (STOP_WIDTH),
        .CHACK_TYPE (CHACK_TYPE)
    ) uart_rx_inst (
        .clk         (clk),
        .reset       (reset),
        .uart_rxd    (uart_rxd),
        .uart_rx_data(rx_data),
        .uart_rx_en  (rx_valid)
    );

    // 状态
    localparam IDLE      = 2'd0;
    localparam WAIT_CMD  = 2'd1;
    localparam WAIT_DATA = 2'd2;
    localparam WAIT_TAIL = 2'd3;

    // 命令
    localparam CMD_START_ALL    = 8'h01;
    localparam CMD_START_SINGLE = 8'h02;
    localparam CMD_QUERY        = 8'h03;

    reg [1:0] state;
    reg [7:0] cmd_reg;
    reg [7:0] data_reg;

    // “距离上一个收到字节”的计时器：帧内才计时；每收到字节就清零
    reg [31:0] gap_cnt;
    wire in_frame = (state != IDLE);
    wire timeout_hit = in_frame && (gap_cnt >= FRAME_TIMEOUT_CYCLES);

    always @(posedge clk) begin
        if (reset) begin
            gap_cnt <= 32'd0;
        end else begin
            if (!in_frame) begin
                gap_cnt <= 32'd0;
            end else begin
                if (rx_valid) begin
                    gap_cnt <= 32'd0;
                end else begin
                    gap_cnt <= gap_cnt + 1'b1;
                end
            end
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            state            <= IDLE;
            cmd_reg          <= 8'd0;
            data_reg         <= 8'd0;

            cmd_start_all    <= 1'b0;
            cmd_start_single <= 1'b0;
            cmd_channel      <= 3'd0;
            cmd_query        <= 1'b0;
            cmd_valid        <= 1'b0;
        end else begin
            // 单周期脉冲输出
            cmd_valid        <= 1'b0;
            cmd_start_all    <= 1'b0;
            cmd_start_single <= 1'b0;
            cmd_query        <= 1'b0;

            if (timeout_hit) begin
                state <= IDLE;
            end else if (rx_valid) begin
                // 强自同步：任何时候遇到 0xAA 都认为是新帧开始
                if (rx_data == 8'hAA) begin
                    state   <= WAIT_CMD;
                    cmd_reg <= 8'd0;
                    data_reg<= 8'd0;
                end else begin
                    case (state)
                        IDLE: begin
                            // 只等帧头，其他忽略
                            state <= IDLE;
                        end

                        WAIT_CMD: begin
                            cmd_reg <= rx_data;
                            if (rx_data == CMD_START_SINGLE) begin
                                state <= WAIT_DATA;
                            end else if (rx_data == CMD_START_ALL || rx_data == CMD_QUERY) begin
                                state <= WAIT_TAIL;
                            end else begin
                                state <= IDLE;
                            end
                        end

                        WAIT_DATA: begin
                            data_reg <= rx_data;
                            state <= WAIT_TAIL;
                        end

                        WAIT_TAIL: begin
                            if (rx_data == 8'h55) begin
                                // 帧完整 -> 输出
                                case (cmd_reg)
                                    CMD_START_ALL: begin
                                        cmd_valid     <= 1'b1;
                                        cmd_start_all <= 1'b1;
                                    end
                                    CMD_START_SINGLE: begin
                                        if (data_reg[2:0] <= 3'd4) begin
                                            cmd_valid        <= 1'b1;
                                            cmd_start_single <= 1'b1;
                                            cmd_channel      <= data_reg[2:0];
                                        end
                                    end
                                    CMD_QUERY: begin
                                        cmd_valid <= 1'b1;
                                        cmd_query <= 1'b1;
                                    end
                                endcase
                            end
                            state <= IDLE;
                        end
                    endcase
                end
            end
        end
    end

endmodule
