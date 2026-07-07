`timescale 1ns / 1ps
module multi_channel
#(
    parameter CLK_FREQ = 50000000
)
(
    input                   clk,
    input                   reset,
    
    // ============ 命令输入（来自LoRa）============
    input                   cmd_start_all,      // 启动5通道测量
    input                   cmd_start_single,   // 单通道测量
    input       [2:0]       cmd_channel,        // 通道号(0-4)
    input                   cmd_valid,          // 命令有效
    
    // ============ 测量接口（来自mode_selector，150MHz时钟域）============
    input       [11:0]      mode_value,         // 众数测量值
    input                   mode_update,        // 测量完成脉冲
    
    // ============ 通道选择输出（连接多路选择器）============
    output reg  [2:0]       channel_sel,
    
    // ============ 测量启动输出（代替ESP32）============
    output reg              lora_start,         // 启动测量信号
    
    // ============ 测量结果输出 ============
    output reg  [11:0]      result_ch0,
    output reg  [11:0]      result_ch1,
    output reg  [11:0]      result_ch2,
    output reg  [11:0]      result_ch3,
    output reg  [11:0]      result_ch4,
    
    // ============ 状态输出 ============
    output reg              measure_done,       // 全部完成
    output reg              measuring,          // 正在测量
    output reg              is_single_mode,     // 单通道模式
    output reg  [2:0]       done_channel        // 完成的通道
);

    // ============ 时间参数 ============
    localparam SETTLE_TIME     = CLK_FREQ / 10;     // 100ms 通道切换稳定
    localparam START_PULSE     = CLK_FREQ / 100;    // 10ms 启动脉冲宽度
    localparam MEASURE_TIMEOUT = CLK_FREQ * 5;      // 5s 测量超时
    
    // ============ 状态机 ============
    localparam IDLE           = 4'd0;
    localparam SWITCH_CHANNEL = 4'd1;
    localparam WAIT_SETTLE    = 4'd2;
    localparam START_PULSE_ST = 4'd3;   // 发送启动脉冲
    localparam WAIT_MEASURE   = 4'd4;   // 等待测量完成
    localparam STORE_RESULT   = 4'd5;
    localparam NEXT_CHANNEL   = 4'd6;
    localparam ALL_DONE       = 4'd7;
    localparam SINGLE_DONE    = 4'd8;
    
    // ============ 跨时钟域同步 ============
    reg         mode_update_sync1, mode_update_sync2, mode_update_sync3;
    reg [11:0]  mode_value_sync;
    wire        mode_update_posedge;
    
    always @(posedge clk) begin
        if (reset) begin
            mode_update_sync1 <= 1'b0;
            mode_update_sync2 <= 1'b0;
            mode_update_sync3 <= 1'b0;
            mode_value_sync <= 12'd0;
        end
        else begin
            mode_update_sync1 <= mode_update;
            mode_update_sync2 <= mode_update_sync1;
            mode_update_sync3 <= mode_update_sync2;
            
            // 在上升沿锁存数据
            if (mode_update_sync2 && !mode_update_sync3) begin
                mode_value_sync <= mode_value;
            end
        end
    end
    
    assign mode_update_posedge = mode_update_sync2 && !mode_update_sync3;
    
    // ============ 寄存器 ============
    reg [3:0]   state;
    reg [2:0]   channel_index;
    reg [31:0]  timer;
    reg         single_mode;
    reg [11:0]  current_result;
    reg         result_captured;
    
    // ============ 主状态机 ============
    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            channel_sel <= 3'd0;
            channel_index <= 3'd0;
            timer <= 32'd0;
            single_mode <= 1'b0;
            current_result <= 12'd0;
            result_captured <= 1'b0;
            lora_start <= 1'b0;
            result_ch0 <= 12'd0;
            result_ch1 <= 12'd0;
            result_ch2 <= 12'd0;
            result_ch3 <= 12'd0;
            result_ch4 <= 12'd0;
            measure_done <= 1'b0;
            measuring <= 1'b0;
            is_single_mode <= 1'b0;
            done_channel <= 3'd0;
        end
        else begin
            measure_done <= 1'b0;
            
            case (state)
                // ========== 空闲 ==========
                IDLE: begin
                    measuring <= 1'b0;
                    lora_start <= 1'b0;
                    timer <= 32'd0;
                    result_captured <= 1'b0;
                    
                    if (cmd_valid && cmd_start_all) begin
                        single_mode <= 1'b0;
                        is_single_mode <= 1'b0;
                        channel_index <= 3'd0;
                        measuring <= 1'b1;
                        state <= SWITCH_CHANNEL;
                    end
                    else if (cmd_valid && cmd_start_single) begin
                        single_mode <= 1'b1;
                        is_single_mode <= 1'b1;
                        channel_index <= cmd_channel;
                        measuring <= 1'b1;
                        state <= SWITCH_CHANNEL;
                    end
                end
                
                // ========== 切换通道 ==========
                SWITCH_CHANNEL: begin
                    channel_sel <= channel_index;
                    timer <= 32'd0;
                    result_captured <= 1'b0;
                    state <= WAIT_SETTLE;
                end
                
                // ========== 等待稳定 ==========
                WAIT_SETTLE: begin
                    timer <= timer + 1'b1;
                    if (timer >= SETTLE_TIME) begin
                        timer <= 32'd0;
                        state <= START_PULSE_ST;
                    end
                end
                
                // ========== 发送启动脉冲 ==========
                START_PULSE_ST: begin
                    lora_start <= 1'b1;
                    timer <= timer + 1'b1;
                    if (timer >= START_PULSE) begin
                        lora_start <= 1'b0;
                        timer <= 32'd0;
                        state <= WAIT_MEASURE;
                    end
                end
                
                // ========== 等待测量完成 ==========
                WAIT_MEASURE: begin
                    timer <= timer + 1'b1;
                    
                    // 检测mode_update脉冲
                    if (mode_update_posedge && !result_captured) begin
                        current_result <= mode_value_sync;
                        result_captured <= 1'b1;
                        state <= STORE_RESULT;
                    end
                    
                    // 超时
                    if (timer >= MEASURE_TIMEOUT) begin
                        current_result <= 12'hFFF;
                        state <= STORE_RESULT;
                    end
                end
                
                // ========== 存储结果 ==========
                STORE_RESULT: begin
                    case (channel_index)
                        3'd0: result_ch0 <= current_result;
                        3'd1: result_ch1 <= current_result;
                        3'd2: result_ch2 <= current_result;
                        3'd3: result_ch3 <= current_result;
                        3'd4: result_ch4 <= current_result;
                    endcase
                    
                    if (single_mode) begin
                        done_channel <= channel_index;
                        state <= SINGLE_DONE;
                    end
                    else begin
                        state <= NEXT_CHANNEL;
                    end
                end
                
                // ========== 下一通道 ==========
                NEXT_CHANNEL: begin
                    if (channel_index >= 3'd4) begin
                        state <= ALL_DONE;
                    end
                    else begin
                        channel_index <= channel_index + 1'b1;
                        state <= SWITCH_CHANNEL;
                    end
                end
                
                // ========== 完成 ==========
                ALL_DONE: begin
                    measure_done <= 1'b1;
                    measuring <= 1'b0;
                    state <= IDLE;
                end
                
                SINGLE_DONE: begin
                    measure_done <= 1'b1;
                    measuring <= 1'b0;
                    done_channel <= channel_index;
                    state <= IDLE;
                end
                
                default: state <= IDLE;
            endcase
        end
    end

endmodule