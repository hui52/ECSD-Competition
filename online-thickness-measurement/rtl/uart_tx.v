`timescale 1ns / 1ps

module uart_tx #(
    parameter CLK_FREQ    = 50000000,   // 时钟频率
    parameter BAUD_RATE   = 115200,     // 波特率
    parameter DATA_WIDTH  = 8,          // 数据位宽：5-9位
    parameter STOP_WIDTH  = 1,          // 停止位宽度：1或2位
    parameter CHACK_TYPE  = 0           // 校验类型：0=无校验，1=奇校验，2=偶校验
)(
    input                           clk,
    input                           reset,
    
    // 数据接口
    input       [DATA_WIDTH-1:0]    tx_data,    // 待发送数据
    input                           tx_start,     // 发送启动脉冲（1个时钟周期）
    output reg                      tx_busy,      // 发送忙标志
    
    // UART信号
    output reg                      uart_txd      // UART发送线
);

// 波特率分频
localparam BAUD_DIV = CLK_FREQ / BAUD_RATE;

// 状态定义
localparam TX_IDLE   = 3'd0;
localparam TX_START  = 3'd1;
localparam TX_DATA   = 3'd2;
localparam TX_PARITY = 3'd3;
localparam TX_STOP   = 3'd4;

// 内部信号
reg [2:0]               tx_state;
reg [15:0]              clk_cnt;
reg [3:0]               bit_cnt;
reg [DATA_WIDTH-1:0]    tx_shift_reg;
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
        tx_state <= TX_IDLE;
        clk_cnt <= 16'd0;
        bit_cnt <= 4'd0;
        uart_txd <= 1'b1;       // 空闲为高电平
        tx_busy <= 1'b0;
        tx_shift_reg <= {DATA_WIDTH{1'b0}};
        parity_bit <= 1'b0;
        stop_bit_cnt <= 2'd0;
    end
    else begin
        case (tx_state)
            TX_IDLE: begin
                uart_txd <= 1'b1;   // 空闲为高
                clk_cnt <= 16'd0;
                bit_cnt <= 4'd0;
                stop_bit_cnt <= 2'd0;
                
                if (tx_start) begin
                    // 启动发送
                    tx_shift_reg <= tx_data;
                    parity_bit <= calc_parity(tx_data, CHACK_TYPE);
                    tx_busy <= 1'b1;
                    tx_state <= TX_START;
                end
                else begin
                    tx_busy <= 1'b0;
                end
            end
            
            TX_START: begin
                uart_txd <= 1'b0;   // 发送起始位（低电平）
                
                if (clk_cnt == BAUD_DIV - 1) begin
                    clk_cnt <= 16'd0;
                    tx_state <= TX_DATA;
                end
                else begin
                    clk_cnt <= clk_cnt + 16'd1;
                end
            end
            
            TX_DATA: begin
                uart_txd <= tx_shift_reg[0];  // LSB先发送
                
                if (clk_cnt == BAUD_DIV - 1) begin
                    clk_cnt <= 16'd0;
                    tx_shift_reg <= {{1'b0}, tx_shift_reg[DATA_WIDTH-1:1]};  // 右移
                    
                    if (bit_cnt == DATA_WIDTH - 1) begin
                        // 数据位发送完成
                        bit_cnt <= 4'd0;
                        if (CHACK_TYPE != 0)
                            tx_state <= TX_PARITY;  // 需要发送校验位
                        else
                            tx_state <= TX_STOP;    // 直接发送停止位
                    end
                    else begin
                        bit_cnt <= bit_cnt + 4'd1;
                    end
                end
                else begin
                    clk_cnt <= clk_cnt + 16'd1;
                end
            end
            
            TX_PARITY: begin
                uart_txd <= parity_bit;  // 发送校验位
                
                if (clk_cnt == BAUD_DIV - 1) begin
                    clk_cnt <= 16'd0;
                    tx_state <= TX_STOP;
                end
                else begin
                    clk_cnt <= clk_cnt + 16'd1;
                end
            end
            
            TX_STOP: begin
                uart_txd <= 1'b1;   // 发送停止位（高电平）
                
                if (clk_cnt == BAUD_DIV - 1) begin
                    clk_cnt <= 16'd0;
                    
                    if (stop_bit_cnt == STOP_WIDTH - 1) begin
                        // 所有停止位发送完成
                        stop_bit_cnt <= 2'd0;
                        tx_state <= TX_IDLE;
                    end
                    else begin
                        // 继续发送停止位
                        stop_bit_cnt <= stop_bit_cnt + 2'd1;
                    end
                end
                else begin
                    clk_cnt <= clk_cnt + 16'd1;
                end
            end
            
            default: begin
                tx_state <= TX_IDLE;
            end
        endcase
    end
end

endmodule