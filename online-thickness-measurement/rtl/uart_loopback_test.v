`timescale 1ns / 1ps
//============================================================
// UART 回环测试模块
// 功能：收到什么就发回什么，用于验证UART收发是否正常
//============================================================
module uart_loopback_test (
    input           sys_clk,        // 50MHz 系统时钟
    
    input           lora_rxd,       // UART 接收
    output          lora_txd        // UART 发送
);

parameter CLK_FREQ   = 50000000;
parameter BAUD_RATE  = 115200;

//============================================================
// 简单复位生成（上电后复位几个周期）
//============================================================
reg [7:0] reset_cnt = 8'd0;
reg reset = 1'b1;

always @(posedge sys_clk) begin
    if (reset_cnt < 8'd200) begin
        reset_cnt <= reset_cnt + 1'b1;
        reset <= 1'b1;
    end
    else begin
        reset <= 1'b0;
    end
end

//============================================================
// UART 接收
//============================================================
wire [7:0] rx_data;
wire       rx_valid;

uart_rx_simple #(
    .CLK_FREQ   (CLK_FREQ),
    .BAUD_RATE  (BAUD_RATE)
) uart_rx_inst (
    .clk        (sys_clk),
    .reset      (reset),
    .uart_rxd   (lora_rxd),
    .rx_data    (rx_data),
    .rx_valid   (rx_valid)
);

//============================================================
// UART 发送
//============================================================
reg        tx_en;
reg [7:0]  tx_data;
wire       tx_busy;

uart_tx_simple #(
    .CLK_FREQ   (CLK_FREQ),
    .BAUD_RATE  (BAUD_RATE)
) uart_tx_inst (
    .clk        (sys_clk),
    .reset      (reset),
    .uart_txd   (lora_txd),
    .tx_en      (tx_en),
    .tx_data    (tx_data),
    .tx_busy    (tx_busy)
);

//============================================================
// 回环逻辑：收到数据后立即发回
//============================================================
reg [7:0] rx_buffer;
reg       rx_pending;

always @(posedge sys_clk) begin
    if (reset) begin
        tx_en <= 1'b0;
        tx_data <= 8'd0;
        rx_buffer <= 8'd0;
        rx_pending <= 1'b0;
    end
    else begin
        tx_en <= 1'b0;  // 默认不发送
        
        // 收到新数据，存入缓冲
        if (rx_valid) begin
            rx_buffer <= rx_data;
            rx_pending <= 1'b1;
        end
        
        // 有待发送数据且发送器空闲
        if (rx_pending && !tx_busy && !tx_en) begin
            tx_en <= 1'b1;
            tx_data <= rx_buffer;
            rx_pending <= 1'b0;
        end
    end
end

endmodule

//============================================================
// 简化版 UART 接收模块
//============================================================
module uart_rx_simple #(
    parameter CLK_FREQ  = 50000000,
    parameter BAUD_RATE = 115200
)(
    input            clk,
    input            reset,
    input            uart_rxd,
    output reg [7:0] rx_data,
    output reg       rx_valid
);

localparam CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;

// 状态定义
localparam IDLE      = 3'd0;
localparam START_BIT = 3'd1;
localparam DATA_BITS = 3'd2;
localparam STOP_BIT  = 3'd3;
localparam DONE      = 3'd4;

// 输入同步
reg rxd_d1, rxd_d2;
always @(posedge clk) begin
    rxd_d1 <= uart_rxd;
    rxd_d2 <= rxd_d1;
end

reg [2:0]  state;
reg [15:0] clk_cnt;
reg [2:0]  bit_idx;
reg [7:0]  rx_byte;

always @(posedge clk) begin
    if (reset) begin
        state    <= IDLE;
        clk_cnt  <= 16'd0;
        bit_idx  <= 3'd0;
        rx_byte  <= 8'd0;
        rx_data  <= 8'd0;
        rx_valid <= 1'b0;
    end
    else begin
        rx_valid <= 1'b0;  // 默认
        
        case (state)
            IDLE: begin
                clk_cnt <= 16'd0;
                bit_idx <= 3'd0;
                // 检测起始位（下降沿）
                if (rxd_d2 == 1'b0) begin
                    state <= START_BIT;
                end
            end
            
            START_BIT: begin
                // 等到起始位中间
                if (clk_cnt == (CLKS_PER_BIT - 1) / 2) begin
                    if (rxd_d2 == 1'b0) begin
                        clk_cnt <= 16'd0;
                        state <= DATA_BITS;
                    end
                    else begin
                        state <= IDLE;  // 假起始位
                    end
                end
                else begin
                    clk_cnt <= clk_cnt + 1'b1;
                end
            end
            
            DATA_BITS: begin
                if (clk_cnt == CLKS_PER_BIT - 1) begin
                    clk_cnt <= 16'd0;
                    rx_byte[bit_idx] <= rxd_d2;
                    
                    if (bit_idx == 3'd7) begin
                        bit_idx <= 3'd0;
                        state <= STOP_BIT;
                    end
                    else begin
                        bit_idx <= bit_idx + 1'b1;
                    end
                end
                else begin
                    clk_cnt <= clk_cnt + 1'b1;
                end
            end
            
            STOP_BIT: begin
                if (clk_cnt == CLKS_PER_BIT - 1) begin
                    clk_cnt <= 16'd0;
                    state <= DONE;
                end
                else begin
                    clk_cnt <= clk_cnt + 1'b1;
                end
            end
            
            DONE: begin
                rx_data <= rx_byte;
                rx_valid <= 1'b1;
                state <= IDLE;
            end
            
            default: state <= IDLE;
        endcase
    end
end

endmodule

//============================================================
// 简化版 UART 发送模块
//============================================================
module uart_tx_simple #(
    parameter CLK_FREQ  = 50000000,
    parameter BAUD_RATE = 115200
)(
    input            clk,
    input            reset,
    output reg       uart_txd,
    input            tx_en,
    input [7:0]      tx_data,
    output reg       tx_busy
);

localparam CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;

// 状态定义
localparam IDLE      = 3'd0;
localparam START_BIT = 3'd1;
localparam DATA_BITS = 3'd2;
localparam STOP_BIT  = 3'd3;
localparam DONE      = 3'd4;

reg [2:0]  state;
reg [15:0] clk_cnt;
reg [2:0]  bit_idx;
reg [7:0]  tx_byte;

always @(posedge clk) begin
    if (reset) begin
        state    <= IDLE;
        clk_cnt  <= 16'd0;
        bit_idx  <= 3'd0;
        tx_byte  <= 8'd0;
        uart_txd <= 1'b1;
        tx_busy  <= 1'b0;
    end
    else begin
        case (state)
            IDLE: begin
                uart_txd <= 1'b1;
                clk_cnt  <= 16'd0;
                bit_idx  <= 3'd0;
                tx_busy  <= 1'b0;
                
                if (tx_en) begin
                    tx_byte <= tx_data;
                    tx_busy <= 1'b1;
                    state   <= START_BIT;
                end
            end
            
            START_BIT: begin
                uart_txd <= 1'b0;  // 起始位
                
                if (clk_cnt == CLKS_PER_BIT - 1) begin
                    clk_cnt <= 16'd0;
                    state   <= DATA_BITS;
                end
                else begin
                    clk_cnt <= clk_cnt + 1'b1;
                end
            end
            
            DATA_BITS: begin
                uart_txd <= tx_byte[bit_idx];
                
                if (clk_cnt == CLKS_PER_BIT - 1) begin
                    clk_cnt <= 16'd0;
                    
                    if (bit_idx == 3'd7) begin
                        bit_idx <= 3'd0;
                        state   <= STOP_BIT;
                    end
                    else begin
                        bit_idx <= bit_idx + 1'b1;
                    end
                end
                else begin
                    clk_cnt <= clk_cnt + 1'b1;
                end
            end
            
            STOP_BIT: begin
                uart_txd <= 1'b1;  // 停止位
                
                if (clk_cnt == CLKS_PER_BIT - 1) begin
                    clk_cnt <= 16'd0;
                    state   <= DONE;
                end
                else begin
                    clk_cnt <= clk_cnt + 1'b1;
                end
            end
            
            DONE: begin
                tx_busy <= 1'b0;
                state   <= IDLE;
            end
            
            default: state <= IDLE;
        endcase
    end
end

endmodule