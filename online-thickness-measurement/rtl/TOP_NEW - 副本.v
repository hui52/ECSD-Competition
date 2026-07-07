`timescale 1ns / 1ps
/*
*@author:L_Monster
*@company:JNU
*@date:2025.5.28
*@function:手持仪顶层文件
*第一段代码是上位机的代码,第二段是AIR780E的代码,第三段是RK3506的代码,后面的是FPGA的代码,主要功能是上位机通过MQTT发送指令给AIR780E来切换通道,AIR780与RK3506的串口3连接,FPGA的两路串口与RK3506的两路串口连接,一路800点负责绘制波形,一路8000点负责计算,现在这段代码有一个bug,在我点击扫描的时候有的时候不会有波形显示,但是可以计算,有的时候点击单次通道的波形也绘制不出正确的波形,正确的波形应该时一个超声波信号的主波和对应的回波信号,可能是什么原因,写出完整的修复代码
* 指令说明:
*   RXD1 收到 0xA5     -> 启动ADC/DAC，TXD1持续发送802字节帧（帧头0xAA/帧尾0xBB），收到0x6A才停止
*   RXD1 收到 0x6A     -> 停止TXD1，产生15周期软复位清空状态机残留
*   RXD1 收到 0xB1~0xB5-> 停止两路采集，切换继电器，产生15周期软复位彻底清空残留
*   RXD2 收到 0x5A     -> 启动ADC/DAC，TXD2持续发送8000字节帧，收到0x6A才停止
*   RXD2 收到 0x6A     -> 停止TXD2，产生15周期软复位清空状态机残留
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
    input                       uart_rxd_1,   // 串口1 RXD：接收 0xA5/0x6A/0xB1~0xB5
    input                       uart_rxd_2,   // 串口2 RXD：接收 0x5A/0x6A
    output                      uart_txd_1,
    output                      uart_txd_2,
    //output                      ctrl,
    output          [4:0]       relay
);

parameter CLK_FREQ  = 50000000;
parameter BAUD_RATE = 921600;
parameter DATA_WIDTH = 8;
parameter STOP_WIDTH = 1;
parameter CHACK_TYPE = 0;

// =====================================================
// 时钟与复位
// =====================================================
wire        reset;          // 硬件复位，高电平有效
wire        clk_125m;
wire        clk_150m;
wire        clk_150m_45;
wire        clk;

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

// =====================================================
// 串口1 接收（RXD1）
// =====================================================
wire [7:0]  cmd_rx1_data;
wire        cmd_rx1_en;

uart_rx #(
    .CLK_FREQ   (CLK_FREQ   ),
    .BAUD_RATE  (BAUD_RATE  ),
    .DATA_WIDTH (DATA_WIDTH ),
    .STOP_WIDTH (STOP_WIDTH ),
    .CHACK_TYPE (CHACK_TYPE )
) u_cmd_rx1 (
    .clk            (clk          ),
    .reset          (reset        ),
    .uart_rxd       (uart_rxd_1   ),
    .rx_data        (cmd_rx1_data ),
    .rx_data_valid  (cmd_rx1_en   ),
    .rx_parity_error(             )
);

// =====================================================
// 串口2 接收（RXD2）
// =====================================================
wire [7:0]  cmd_rx2_data;
wire        cmd_rx2_en;

uart_rx #(
    .CLK_FREQ   (CLK_FREQ   ),
    .BAUD_RATE  (BAUD_RATE  ),
    .DATA_WIDTH (DATA_WIDTH ),
    .STOP_WIDTH (STOP_WIDTH ),
    .CHACK_TYPE (CHACK_TYPE )
) u_cmd_rx2 (
    .clk            (clk          ),
    .reset          (reset        ),
    .uart_rxd       (uart_rxd_2   ),
    .rx_data        (cmd_rx2_data ),
    .rx_data_valid  (cmd_rx2_en   ),
    .rx_parity_error(             )
);

// =====================================================
// 指令解码（组合逻辑，单周期有效）
// =====================================================
wire cmd_rx1_is_ch   = cmd_rx1_en && (cmd_rx1_data >= 8'hB1) && (cmd_rx1_data <= 8'hB5);
wire cmd_rx1_is_stop = cmd_rx1_en && (cmd_rx1_data == 8'h6A);
wire cmd_rx2_is_stop = cmd_rx2_en && (cmd_rx2_data == 8'h6A);

// =====================================================
// 软复位生成器
//
//   触发：RXD1收到0x6A  /  RXD2收到0x6A  /  RXD1收到0xB1~0xB5
//   时长：15个clk周期（50MHz下=300ns，远超状态机一个状态周期）
//   极性：高电平有效，与硬件 reset 相同
//
//   效果：
//     - wave_capture_system   内 adc_capture_ctrl + uart_tx_ctrl 状态机归零
//     - wave_capture_system_2 内 adc_capture_ctrl_2 + uart_tx_ctrl_2 状态机归零
//     - trigger_sig 被 dds_active 拉低，FIFO 写入停止
//     - FIFO 读侧被 uart_tx_ctrl 复位后不再读出，残留数据不会发出
// =====================================================
localparam SOFT_RST_CYCLES = 15;

reg [3:0] soft_rst_cnt;

always @(posedge clk) begin
    if (reset) begin
        soft_rst_cnt <= 4'd0;
    end else if (cmd_rx1_is_stop || cmd_rx2_is_stop || cmd_rx1_is_ch) begin
        soft_rst_cnt <= SOFT_RST_CYCLES;      // 装载，开始计数
    end else if (soft_rst_cnt != 4'd0) begin
        soft_rst_cnt <= soft_rst_cnt - 4'd1;  // 倒计时
    end
end

wire soft_rst = (soft_rst_cnt != 4'd0);  // 高电平有效

// 合并复位：送给两路 wave_capture_system
wire sys_rst = reset | soft_rst;

// =====================================================
// dds_active 控制
// =====================================================

// RXD1：0xA5 启动，0x6A 或通道切换 均停止
reg dds_active_a5;
always @(posedge clk) begin
    if (reset) begin
        dds_active_a5 <= 1'b0;
    end else if (cmd_rx1_en && cmd_rx1_data == 8'hA5) begin
        dds_active_a5 <= 1'b1;
    end else if (cmd_rx1_is_stop || cmd_rx1_is_ch) begin
        dds_active_a5 <= 1'b0;
    end
end

// RXD2：0x5A 启动，0x6A 或通道切换 均停止
reg dds_active_5a;
always @(posedge clk) begin
    if (reset) begin
        dds_active_5a <= 1'b0;
    end else if (cmd_rx2_en && cmd_rx2_data == 8'h5A) begin
        dds_active_5a <= 1'b1;
    end else if (cmd_rx2_is_stop || cmd_rx1_is_ch) begin
        dds_active_5a <= 1'b0;
    end
end

wire dds_active = dds_active_a5 | dds_active_5a;

assign dac_sleep = ~dds_active;
assign adc_oe    = ~dds_active;
assign adc_shdn  = ~dds_active;
//assign ctrl      = 1'b0;

// =====================================================
// 继电器通道寄存器
//   独热编码：bit0=ch1, bit1=ch2, bit2=ch3, bit3=ch4, bit4=ch5
//   上电默认通道1，切换在软复位期间完成，新通道启动时继电器已稳定
// =====================================================
reg [4:0] relay_reg;
always @(posedge clk) begin
    if (reset) begin
        relay_reg <= 5'b00000;
    end else if (cmd_rx1_is_ch) begin
        // 0xB1[2:0]=3'b001, 0xB2=3'b010, ..., 0xB5=3'b101
        case (cmd_rx1_data[2:0])
            3'd1: relay_reg <= 5'b10000;
            3'd2: relay_reg <= 5'b01000;
            3'd3: relay_reg <= 5'b00100;
            3'd4: relay_reg <= 5'b00010;
            3'd5: relay_reg <= 5'b00001;
            default: relay_reg <= 5'b00000;
        endcase
    end
end

assign relay = relay_reg;

// =====================================================
// ADC数据处理
// =====================================================
wire        done;
reg  [11:0] adc_data_1;
reg  [11:0] adc_data_2;
wire [11:0] adc_data_3;
wire [11:0] adc_data_4;

always @(posedge clk_150m_45) begin
    adc_data_1 <= adc_data;
    adc_data_2 <= adc_data_1;
end

assign adc_data_3 = ~adc_data_2;
assign adc_data_4 = adc_data_3 + 'd2047;

wire trigger_sig_a5 = done & dds_active_a5;
wire trigger_sig_5a = done & dds_active_5a;

// =====================================================
// 串口1：800点波形帧
//   rst_n 接 sys_rst：软复位期间强制复位状态机，FIFO写停止，
//   uart_tx_ctrl 回到S_IDLE不再读FIFO，彻底清除残留
// =====================================================
wave_capture_system wave_capture_system_inst (
    .clk_adc    (clk_150m_45    ),
    .clk_sys    (clk            ),
    .rst_n      (sys_rst        ),  // ← 软复位接入（高电平有效）
    .adc_data   (adc_data_4     ),
    .trigger_sig(trigger_sig_a5 ),
    .uart_tx    (uart_txd_1     ),
    .tx_done    (               )
);

// =====================================================
// 串口2：8000点计算帧
//   rst_n 接 sys_rst：同上
// =====================================================
wave_capture_system_2 wave_capture_system_inst_2 (
    .clk_adc    (clk_150m_45    ),
    .clk_sys    (clk            ),
    .rst_n      (sys_rst        ),  // ← 软复位接入（高电平有效）
    .adc_data   (adc_data_4     ),
    .trigger_sig(trigger_sig_5a ),
    .uart_tx    (uart_txd_2     ),
    .tx_done    (               )
);

rx_dds #(
    .CLK_FREQ   (CLK_FREQ   ),
    .BAUD_RATE  (BAUD_RATE  ),
    .DATA_WIDTH (DATA_WIDTH ),
    .STOP_WIDTH (STOP_WIDTH ),
    .CHACK_TYPE (CHACK_TYPE )
) rx_dds_inst (
    .clk        (clk        ),
    .reset      (reset      ),  // rx_dds 只用硬件复位，不参与软复位
    .clk_125m   (clk_125m   ),
    .temp       (1'b0       ),
    .avoid_cnt  (12'd400    ),
    .uart_rxd   (1'b1       ),
    .dds_en     (1'b1       ),
    .dac_clk    (dac_clk    ),
    .done       (done       ),
    .dac_data   (dac_data   )
);

assign adc_clk_p = clk_150m;

endmodule