`timescale 1ns / 1ps

module uart_rx #(
    parameter CLK_FREQ    = 50000000,   // 时钟频率
    parameter BAUD_RATE   = 921600,     // 波特率
    parameter DATA_WIDTH  = 8,          // 数据位宽：5-9位
    parameter STOP_WIDTH  = 1,          // 停止位宽度：1或2位
    parameter CHACK_TYPE  = 0           // 校验类型：0=无校验，1=奇校验，2=偶校验
)(
    input                       clk,
    input                       reset,
    
    // UART信号
    input                       uart_rxd,
    
    // 输出接口
    output reg [DATA_WIDTH-1:0] rx_data,        // 接收到的数据
    output reg                  rx_data_valid,  // 数据有效脉冲（持续1个时钟周期）
    output reg                  rx_parity_error // 校验错误标志（仅在CHECK_TYPE!=0时有效）
);

// 波特率分频
localparam BAUD_DIV = CLK_FREQ / BAUD_RATE;

// 状态定义
localparam RX_IDLE   = 3'd0;
localparam RX_START  = 3'd1;
localparam RX_DATA   = 3'd2;
localparam RX_PARITY = 3'd3;
localparam RX_STOP   = 3'd4;

// 内部信号
reg [2:0]               rx_state;
reg [15:0]              clk_cnt;
reg [3:0]               bit_cnt;
reg [DATA_WIDTH-1:0]    rx_shift_reg;
reg                     parity_bit;
reg [1:0]               stop_bit_cnt;

// 计算奇偶校验位
function automatic calc_parity;
    input [DATA_WIDTH-1:0] data;
    input [1:0] check_type;
    integer i;
    reg result;
    begin
        result = 1'b0;
        for (i = 0; i < DATA_WIDTH; i = i + 1) begin
            result = result ^ data[i];
        end
        // check_type: 1=奇校验（parity=1时数据位+校验位中1的个数为奇数）
        //            2=偶校验（parity=0时数据位+校验位中1的个数为偶数）
        if (check_type == 2'd1)      // 奇校验
            calc_parity = ~result;
        else if (check_type == 2'd2) // 偶校验
            calc_parity = result;
        else
            calc_parity = 1'b0;      // 无校验
    end
endfunction

// 状态机
always @(posedge clk) begin
    if (reset) begin
        rx_state <= RX_IDLE;
        clk_cnt <= 16'd0;
        bit_cnt <= 4'd0;
        rx_data <= {DATA_WIDTH{1'b0}};
        rx_data_valid <= 1'b0;
        rx_parity_error <= 1'b0;
        rx_shift_reg <= {DATA_WIDTH{1'b0}};
        parity_bit <= 1'b0;
        stop_bit_cnt <= 2'd0;
    end
    else begin
        rx_data_valid <= 1'b0;      // 默认为低
        rx_parity_error <= 1'b0;    // 默认为低
        
        case (rx_state)
            RX_IDLE: begin
                clk_cnt <= 16'd0;
                bit_cnt <= 4'd0;
                stop_bit_cnt <= 2'd0;
                
                // 检测到起始位（下降沿）
                if (uart_rxd == 1'b0) begin
                    rx_state <= RX_START;
                end
            end
            
            RX_START: begin
                // 在起始位中间采样，确认是起始位
                if (clk_cnt == BAUD_DIV / 2) begin
                    if (uart_rxd == 1'b0) begin
                        // 确认是起始位
                        clk_cnt <= 16'd0;
                        rx_state <= RX_DATA;
                    end
                    else begin
                        // 假起始位，回到IDLE
                        rx_state <= RX_IDLE;
                    end
                end
                else begin
                    clk_cnt <= clk_cnt + 16'd1;
                end
            end
            
            RX_DATA: begin
                // 每个比特时间结束时采样
                if (clk_cnt == BAUD_DIV - 1) begin
                    clk_cnt <= 16'd0;
                    
                    // LSB先接收，右移
                    rx_shift_reg <= {{uart_rxd}, rx_shift_reg[DATA_WIDTH-1:1]};
                    
                    if (bit_cnt == DATA_WIDTH - 1) begin
                        // 数据位接收完成
                        bit_cnt <= 4'd0;
                        if (CHACK_TYPE != 0)
                            rx_state <= RX_PARITY;  // 需要接收校验位
                        else
                            rx_state <= RX_STOP;    // 直接接收停止位
                    end
                    else begin
                        bit_cnt <= bit_cnt + 4'd1;
                    end
                end
                else begin
                    clk_cnt <= clk_cnt + 16'd1;
                end
            end
            
            RX_PARITY: begin
                // 接收校验位
                if (clk_cnt == BAUD_DIV - 1) begin
                    clk_cnt <= 16'd0;
                    parity_bit <= uart_rxd;
                    rx_state <= RX_STOP;
                end
                else begin
                    clk_cnt <= clk_cnt + 16'd1;
                end
            end
            
            RX_STOP: begin
                // 停止位
                if (clk_cnt == BAUD_DIV - 1) begin
                    clk_cnt <= 16'd0;
                    
                    if (stop_bit_cnt == STOP_WIDTH - 1) begin
                        // 所有停止位接收完成
                        stop_bit_cnt <= 2'd0;
                        rx_state <= RX_IDLE;
                        
                        // 检查停止位
                        if (uart_rxd == 1'b1) begin
                            // 停止位正确
                            if (CHACK_TYPE == 0) begin
                                // 无校验，直接输出数据
                                rx_data <= rx_shift_reg;
                                rx_data_valid <= 1'b1;
                            end
                            else begin
                                // 检查校验位
                                if (parity_bit == calc_parity(rx_shift_reg, CHACK_TYPE)) begin
                                    // 校验正确，输出数据
                                    rx_data <= rx_shift_reg;
                                    rx_data_valid <= 1'b1;
                                end
                                else begin
                                    // 校验错误，不输出数据
                                    rx_parity_error <= 1'b1;
                                end
                            end
                        end
                        // 如果停止位错误，丢弃数据
                    end
                    else begin
                        // 继续接收停止位
                        stop_bit_cnt <= stop_bit_cnt + 2'd1;
                    end
                end
                else begin
                    clk_cnt <= clk_cnt + 16'd1;
                end
            end
            
            default: begin
                rx_state <= RX_IDLE;
            end
        endcase
    end
end

endmodule