`timescale 1ns / 1ps

// 模块化版本的顶层模块
module top_simple(
    input                       sys_clk,
    
    // UART接口
    input                       lora_uart_rxd,
    output                      lora_uart_txd,
    
    // 测量接口
    input           [11:0]      interval,       // 12位测量数据
    //input                       mode_valid,     // 测量数据有效
    
    // 模拟开关控制
    output          [2:0]       mux_sel         // 通道选择0-4
);

// 参数定义
parameter CLK_FREQ   = 50000000;
parameter BAUD_RATE  = 115200;

// 内部信号
wire reset;
wire clk;

// 时钟和复位模块
clock_and_reset clock_and_reset_inst (
    .clkin_50m      (sys_clk),
    .clkout_50M     (clk),
    .reset          (reset)
);

// LORA控制模块（调用uart_rx和uart_tx）
lora_ctrl_simple #(
    .CLK_FREQ   (CLK_FREQ),
    .BAUD_RATE  (BAUD_RATE)
) lora_ctrl_simple_inst (
    .clk            (clk),
    .reset          (reset),
    .uart_rxd       (lora_uart_rxd),
    .uart_txd       (lora_uart_txd),
    .interval       (12'b0001_0001_0001),
    //.mode_valid     ('b1),
    .mux_sel        (mux_sel)
);

endmodule