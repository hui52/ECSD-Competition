`timescale 1ns / 1ps
module lora_send
#(
    parameter CLK_FREQ   = 50000000,
    parameter BAUD_RATE  = 115200,
    parameter DATA_WIDTH = 8,
    parameter STOP_WIDTH = 1,
    parameter CHACK_TYPE = 0
)
(
    input               clk,
    input               reset,
    
    input       [11:0]  result_ch0,
    input       [11:0]  result_ch1,
    input       [11:0]  result_ch2,
    input       [11:0]  result_ch3,
    input       [11:0]  result_ch4,
    
    input               send_trigger,
    input               send_single,
    input       [2:0]   single_channel,
    output reg          send_busy,
    output reg          send_done,
    
    // ============ UART接口 ============
    output              uart_txd
);

    // ============ 状态机定义 ============
    localparam IDLE      = 3'd0;
    localparam PREPARE   = 3'd1;
    localparam SEND_BYTE = 3'd2;
    localparam WAIT_TX   = 3'd3;
    localparam DONE      = 3'd4;
    
    // ============ 寄存器 ============
    reg [2:0]   state;
    reg [3:0]   byte_index;
    reg [3:0]   total_bytes;
    reg         is_single;
    reg [2:0]   ch_num;
    
    // 发送缓冲区
    reg [7:0]   tx_buffer_0, tx_buffer_1, tx_buffer_2, tx_buffer_3;
    reg [7:0]   tx_buffer_4, tx_buffer_5, tx_buffer_6, tx_buffer_7;
    reg [7:0]   tx_buffer_8, tx_buffer_9, tx_buffer_10, tx_buffer_11;
    reg [7:0]   tx_buffer_12;
    
    // 当前要发送的字节
    reg [7:0]   current_byte;
    
    // ============ UART发送信号 ============
    reg         tx_en;
    reg [7:0]   tx_data;
    wire        tx_busy;
    
    // ============ UART发送器实例化 ============
    uart_tx #(
        .CLK_FREQ   (CLK_FREQ),
        .BAUD_RATE  (BAUD_RATE),
        .DATA_WIDTH (DATA_WIDTH),
        .STOP_WIDTH (STOP_WIDTH),
        .CHACK_TYPE (CHACK_TYPE)
    ) uart_tx_inst (
        .clk            (clk),
        .reset          (reset),
        .uart_txd       (uart_txd),
        .uart_tx_en     (tx_en),
        .uart_tx_data   (tx_data),
        .uart_tx_busy   (tx_busy)
    );
    
    // ============ 根据索引选择当前字节 ============
    always @(*) begin
        case (byte_index)
            4'd0:  current_byte = tx_buffer_0;
            4'd1:  current_byte = tx_buffer_1;
            4'd2:  current_byte = tx_buffer_2;
            4'd3:  current_byte = tx_buffer_3;
            4'd4:  current_byte = tx_buffer_4;
            4'd5:  current_byte = tx_buffer_5;
            4'd6:  current_byte = tx_buffer_6;
            4'd7:  current_byte = tx_buffer_7;
            4'd8:  current_byte = tx_buffer_8;
            4'd9:  current_byte = tx_buffer_9;
            4'd10: current_byte = tx_buffer_10;
            4'd11: current_byte = tx_buffer_11;
            4'd12: current_byte = tx_buffer_12;
            default: current_byte = 8'h00;
        endcase
    end
    
    // ============ 主状态机 ============
    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            send_busy <= 1'b0;
            send_done <= 1'b0;
            tx_en <= 1'b0;
            tx_data <= 8'd0;
            byte_index <= 4'd0;
            total_bytes <= 4'd0;
            is_single <= 1'b0;
            ch_num <= 3'd0;
            tx_buffer_0 <= 8'd0;
            tx_buffer_1 <= 8'd0;
            tx_buffer_2 <= 8'd0;
            tx_buffer_3 <= 8'd0;
            tx_buffer_4 <= 8'd0;
            tx_buffer_5 <= 8'd0;
            tx_buffer_6 <= 8'd0;
            tx_buffer_7 <= 8'd0;
            tx_buffer_8 <= 8'd0;
            tx_buffer_9 <= 8'd0;
            tx_buffer_10 <= 8'd0;
            tx_buffer_11 <= 8'd0;
            tx_buffer_12 <= 8'd0;
        end
        else begin
            send_done <= 1'b0;
            tx_en <= 1'b0;
            
            case (state)
                // ========== 空闲状态 ==========
                IDLE: begin
                    send_busy <= 1'b0;
                    byte_index <= 4'd0;
                    
                    if (send_trigger) begin
                        send_busy <= 1'b1;
                        is_single <= send_single;
                        ch_num <= single_channel;
                        state <= PREPARE;
                    end
                end
                
                // ========== 准备发送数据 ==========
                PREPARE: begin
                    // 帧头
                    tx_buffer_0 <= 8'hAA;
                    
                    if (is_single) begin
                        // 单通道响应: AA 82 [H] [L] 55
                        tx_buffer_1 <= 8'h82;
                        case (ch_num)
                            3'd0: begin 
                                tx_buffer_2 <= {4'h0, result_ch0[11:8]}; 
                                tx_buffer_3 <= result_ch0[7:0]; 
                            end
                            3'd1: begin 
                                tx_buffer_2 <= {4'h0, result_ch1[11:8]}; 
                                tx_buffer_3 <= result_ch1[7:0]; 
                            end
                            3'd2: begin 
                                tx_buffer_2 <= {4'h0, result_ch2[11:8]}; 
                                tx_buffer_3 <= result_ch2[7:0]; 
                            end
                            3'd3: begin 
                                tx_buffer_2 <= {4'h0, result_ch3[11:8]}; 
                                tx_buffer_3 <= result_ch3[7:0]; 
                            end
                            3'd4: begin 
                                tx_buffer_2 <= {4'h0, result_ch4[11:8]}; 
                                tx_buffer_3 <= result_ch4[7:0]; 
                            end
                            default: begin 
                                tx_buffer_2 <= 8'hFF; 
                                tx_buffer_3 <= 8'hFF; 
                            end
                        endcase
                        tx_buffer_4 <= 8'h55;
                        total_bytes <= 4'd5;
                    end
                    else begin
                        // 5通道响应
                        tx_buffer_1  <= 8'h81;
                        tx_buffer_2  <= {4'h0, result_ch0[11:8]};
                        tx_buffer_3  <= result_ch0[7:0];
                        tx_buffer_4  <= {4'h0, result_ch1[11:8]};
                        tx_buffer_5  <= result_ch1[7:0];
                        tx_buffer_6  <= {4'h0, result_ch2[11:8]};
                        tx_buffer_7  <= result_ch2[7:0];
                        tx_buffer_8  <= {4'h0, result_ch3[11:8]};
                        tx_buffer_9  <= result_ch3[7:0];
                        tx_buffer_10 <= {4'h0, result_ch4[11:8]};
                        tx_buffer_11 <= result_ch4[7:0];
                        tx_buffer_12 <= 8'h55;
                        total_bytes <= 4'd13;
                    end
                    
                    state <= SEND_BYTE;
                end
                
                // ========== 发送一个字节 ==========
                SEND_BYTE: begin
                    if (!tx_busy) begin
                        tx_en <= 1'b1;
                        tx_data <= current_byte;
                        state <= WAIT_TX;
                    end
                end
                
                // ========== 等待发送完成 ==========
                WAIT_TX: begin
                    // 等待tx_en被采样且tx_busy拉高后再等待tx_busy拉低
                    if (!tx_busy && !tx_en) begin
                        if (byte_index >= total_bytes - 1) begin
                            state <= DONE;
                        end
                        else begin
                            byte_index <= byte_index + 1'b1;
                            state <= SEND_BYTE;
                        end
                    end
                end
                
                // ========== 发送完成 ==========
                DONE: begin
                    send_done <= 1'b1;
                    send_busy <= 1'b0;
                    state <= IDLE;
                end
                
                default: state <= IDLE;
            endcase
        end
    end

endmodule