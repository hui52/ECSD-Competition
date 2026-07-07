`timescale 1ns / 1ps
/*
*@author:L_Monster
*@company:JNU
*@date:2025.5.28
*@修改:增加上位机可配置 DDS 频率与周期数
*       做法：把 uart_rxd_1 同时接入 rx_dds 的内部 uart_rx
*       RK3506 在 ttyS1 上发 “0A b0 b1 b2 b3 FF” 帧即可
*       —— 不影响原有 0xA5/0x6A/0xB1~0xBC 单字节指令，因为
*          那些命令不含 0x0A 头字节，两个 uart_rx 并行采样互不干扰
*/
module TOP_NEW(
    input                       sys_clk,

    output          [7:0]       dac_data,
    output                      dac_clk,
    output                      dac_sleep,

    input           [11:0]      adc_data,
    output                      adc_clk_p,
    output                      adc_oe,
    output                      adc_shdn,
    input                       uart_rxd_1,
    input                       uart_rxd_2,
    output                      uart_txd_1,
    output                      uart_txd_2,
    output          [11:0]      relay
);

parameter CLK_FREQ   = 50000000;
parameter BAUD_RATE  = 921600;
parameter DATA_WIDTH = 8;
parameter STOP_WIDTH = 1;
parameter CHACK_TYPE = 0;

wire clk, clk_125m, clk_150m, clk_150m_45, reset;

clock_and_reset clock_and_reset (
    .clkin_50m  (sys_clk),
    .clkout_50M (clk    ),
    .reset      (reset  )
);

clock clock_inst (
    .inclk0 (clk        ),
    .c0     (clk_125m   ),
    .c1     (clk_150m_45),
    .c2     (clk_150m   )
);

// ============ 串口1 接收 ============
wire [7:0]  cmd_rx1_data;
wire        cmd_rx1_en;
uart_rx #(.CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE),
          .DATA_WIDTH(DATA_WIDTH), .STOP_WIDTH(STOP_WIDTH),
          .CHACK_TYPE(CHACK_TYPE)) u_cmd_rx1 (
    .clk(clk), .reset(reset),
    .uart_rxd(uart_rxd_1),
    .rx_data(cmd_rx1_data), .rx_data_valid(cmd_rx1_en),
    .rx_parity_error()
);

// ============ 串口2 接收 ============
wire [7:0]  cmd_rx2_data;
wire        cmd_rx2_en;
uart_rx #(.CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE),
          .DATA_WIDTH(DATA_WIDTH), .STOP_WIDTH(STOP_WIDTH),
          .CHACK_TYPE(CHACK_TYPE)) u_cmd_rx2 (
    .clk(clk), .reset(reset),
    .uart_rxd(uart_rxd_2),
    .rx_data(cmd_rx2_data), .rx_data_valid(cmd_rx2_en),
    .rx_parity_error()
);

// ============ 指令解码 ============
wire cmd_rx1_is_ch   = cmd_rx1_en && (cmd_rx1_data >= 8'hB1) && (cmd_rx1_data <= 8'hBC);
wire cmd_rx1_is_stop = cmd_rx1_en && (cmd_rx1_data == 8'h6A);
wire cmd_rx2_is_stop = cmd_rx2_en && (cmd_rx2_data == 8'h6A);

// ============ 软复位 ============
localparam SOFT_RST_CYCLES = 15;
reg [3:0] soft_rst_cnt;
always @(posedge clk) begin
    if (reset)                                                          soft_rst_cnt <= 4'd0;
    else if (cmd_rx1_is_stop || cmd_rx2_is_stop || cmd_rx1_is_ch)       soft_rst_cnt <= SOFT_RST_CYCLES;
    else if (soft_rst_cnt != 4'd0)                                       soft_rst_cnt <= soft_rst_cnt - 4'd1;
end
wire soft_rst = (soft_rst_cnt != 4'd0);
wire sys_rst  = reset | soft_rst;

// ============ dds_active ============
reg dds_active_a5;
always @(posedge clk) begin
    if (reset)                                          dds_active_a5 <= 1'b0;
    else if (cmd_rx1_en && cmd_rx1_data == 8'hA5)        dds_active_a5 <= 1'b1;
    else if (cmd_rx1_is_stop || cmd_rx1_is_ch)           dds_active_a5 <= 1'b0;
end

reg dds_active_5a;
always @(posedge clk) begin
    if (reset)                                          dds_active_5a <= 1'b0;
    else if (cmd_rx2_en && cmd_rx2_data == 8'h5A)        dds_active_5a <= 1'b1;
    else if (cmd_rx2_is_stop || cmd_rx1_is_ch)           dds_active_5a <= 1'b0;
end

wire dds_active = dds_active_a5 | dds_active_5a;

assign dac_sleep = 1'b0;
assign adc_oe    = 1'b0;
assign adc_shdn  = 1'b0;

// ============ 继电器 ============
reg [11:0] relay_reg;
always @(posedge clk) begin
    if (reset)                          relay_reg <= 12'b0;
    else if (cmd_rx1_is_ch) begin
        case (cmd_rx1_data[3:0])
            4'd1:  relay_reg <= 12'b000000000001;
            4'd2:  relay_reg <= 12'b000000000010;
            4'd3:  relay_reg <= 12'b000000000100;
            4'd4:  relay_reg <= 12'b000000001000;
            4'd5:  relay_reg <= 12'b000000010000;
            4'd6:  relay_reg <= 12'b000000100000;
            4'd7:  relay_reg <= 12'b000001000000;
            4'd8:  relay_reg <= 12'b000010000000;
            4'd9:  relay_reg <= 12'b000100000000;
            4'd10: relay_reg <= 12'b001000000000;
            4'd11: relay_reg <= 12'b010000000000;
            4'd12: relay_reg <= 12'b100000000000;
            default: relay_reg <= 12'b0;
        endcase
    end
end
assign relay = relay_reg;

// ============ ADC 数据 ============
wire        done;
reg  [11:0] adc_data_1, adc_data_2;
wire [11:0] adc_data_3, adc_data_4;

always @(posedge clk_150m_45) begin
    adc_data_1 <= adc_data;
    adc_data_2 <= adc_data_1;
end
assign adc_data_3 = ~adc_data_2;
assign adc_data_4 = adc_data_3 + 'd2047;

wire trigger_sig_a5 = done & dds_active_a5;
wire trigger_sig_5a = done & dds_active_5a;

// ============ 串口1: 800点波形 ============
wave_capture_system wave_capture_system_inst (
    .clk_adc(clk_150m_45), .clk_sys(clk), .rst_n(sys_rst),
    .adc_data(adc_data_4), .trigger_sig(trigger_sig_a5),
    .uart_tx(uart_txd_1), .tx_done()
);

// ============ 串口2: 8000点计算 ============
wave_capture_system_2 wave_capture_system_inst_2 (
    .clk_adc(clk_150m_45), .clk_sys(clk), .rst_n(sys_rst),
    .adc_data(adc_data_4), .trigger_sig(trigger_sig_5a),
    .uart_tx(uart_txd_2), .tx_done()
);

// ============ DDS（★ 关键改动：因板上 RK3506-ttyS1↔FPGA-rxd2 交叉接线，
//     rx_dds 必须接 uart_rxd_2 才能收到 RK3506 ttyS1 发来的配置帧）============
rx_dds #(
    .CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE),
    .DATA_WIDTH(DATA_WIDTH), .STOP_WIDTH(STOP_WIDTH),
    .CHACK_TYPE(CHACK_TYPE)
) rx_dds_inst (
    .clk        (clk        ),
    .reset      (reset      ),
    .clk_125m   (clk_125m   ),
    .temp       (1'b0       ),
    .avoid_cnt  (12'd400    ),
    .uart_rxd   (uart_rxd_2 ),  // ★ 接 uart_rxd_2（板上对应 RK3506 ttyS1）
    .dds_en     (1'b1       ),
    .dac_clk    (dac_clk    ),
    .done       (done       ),
    .dac_data   (dac_data   )
);

assign adc_clk_p = clk_150m;

endmodule