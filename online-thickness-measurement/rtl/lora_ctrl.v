`timescale 1ns / 1ps

module lora_ctrl #(
    parameter CLK_FREQ   = 50000000,   
    parameter BAUD_RATE  = 115200,     
    parameter DATA_WIDTH = 8,
    parameter STOP_WIDTH = 1,
    parameter CHACK_TYPE = 0
)(
    input                       clk,
    input                       reset,
    
    input                       uart_rxd,      
    output                      uart_txd,      
    
    input           [11:0]      measure_data,  
    input                       measure_valid, 
    
    output reg      [2:0]       mux_sel,       
    
    output          [7:0]       debug_state    
);

localparam FRAME_HEAD       = 8'hAA;
localparam FRAME_TAIL       = 8'h55;

localparam CMD_START_ALL    = 8'h01;  
localparam CMD_START_ONE    = 8'h02;  
localparam CMD_QUERY        = 8'h03;  

localparam RESP_ALL         = 8'h81;  
localparam RESP_ONE         = 8'h82;  

localparam STABLE_TIME      = 25000;        
localparam MEASURE_TIMEOUT  = 100000000;    

wire [7:0]  rx_data;
wire        rx_data_valid;

uart_rx #(
    .CLK_FREQ   (CLK_FREQ   ),
    .BAUD_RATE  (BAUD_RATE  ),
    .DATA_WIDTH (DATA_WIDTH ),
    .STOP_WIDTH (STOP_WIDTH ),
    .CHACK_TYPE (CHACK_TYPE )
) uart_rx_inst (
    .clk            (clk),
    .reset          (reset),
    .uart_rxd       (uart_rxd),
    .rx_data        (rx_data),
    .rx_data_valid  (rx_data_valid)
);

reg [7:0]   tx_data;
reg         tx_start;
wire        tx_busy;

uart_tx #(
    .CLK_FREQ   (CLK_FREQ   ),
    .BAUD_RATE  (BAUD_RATE  ),
    .DATA_WIDTH (DATA_WIDTH ),
    .STOP_WIDTH (STOP_WIDTH ),
    .CHACK_TYPE (CHACK_TYPE )
) uart_tx_inst (
    .clk        (clk),
    .reset      (reset),
    .tx_data    (tx_data),
    .tx_start   (tx_start),
    .tx_busy    (tx_busy),
    .uart_txd   (uart_txd)
);

reg [11:0] ch_data [0:4];  // 5个通道的测量数据

reg measure_valid_d1;
wire measure_valid_posedge;

always @(posedge clk) begin
    if (reset)
        measure_valid_d1 <= 1'b0;
    else
        measure_valid_d1 <= measure_valid;
end

assign measure_valid_posedge = measure_valid && !measure_valid_d1;

//assign measure_valid_posedge = 'b1;

reg [4:0]  main_state;
reg [2:0]  current_ch;     // 当前通道
reg [2:0]  target_ch;      // 目标通道（单通道测量时使用）
reg [2:0]  total_ch;       // 总通道数（0=查询，1=单通道，5=全通道）
reg [7:0]  cmd_type;       // 命令类型
reg [7:0]  resp_type;      // 响应类型
reg [3:0]  tx_cnt;         // 发送字节计数
reg [3:0]  tx_total;       // 总发送字节数

reg [27:0] stable_cnt;     // 稳定等待计数
reg [27:0] measure_cnt;    // 测量超时计数
reg [7:0]  tx_delay_cnt;   // 发送延迟

// 状态定义
localparam MAIN_IDLE         = 5'd0;
localparam MAIN_GOT_AA       = 5'd1;
localparam MAIN_GOT_CMD      = 5'd2;
localparam MAIN_GOT_PARAM    = 5'd3;
localparam MAIN_SET_CHANNEL  = 5'd4;
localparam MAIN_WAIT_STABLE  = 5'd5;
localparam MAIN_WAIT_MEASURE = 5'd6;
localparam MAIN_STORE_DATA   = 5'd7;
localparam MAIN_NEXT_CHANNEL = 5'd8;
localparam MAIN_PREP_SEND    = 5'd9;
localparam MAIN_SEND_BYTE    = 5'd10;
localparam MAIN_WAIT_TX      = 5'd11;
localparam MAIN_DELAY        = 5'd12;

assign debug_state = {3'b0, main_state};

reg [7:0] response_data;

always @(*) begin
    case(tx_cnt)
        4'd0: begin
            response_data = FRAME_HEAD;
        end
        
        4'd1: begin
            response_data = resp_type;
        end
        
        4'd2:  response_data = {4'h0, ch_data[0][11:8]};  // CH0高
        4'd3:  response_data = ch_data[0][7:0];           // CH0低
        4'd4:  response_data = {4'h0, ch_data[1][11:8]};  // CH1高
        4'd5:  response_data = ch_data[1][7:0];           // CH1低
        4'd6:  response_data = {4'h0, ch_data[2][11:8]};  // CH2高
        4'd7:  response_data = ch_data[2][7:0];           // CH2低
        4'd8:  response_data = {4'h0, ch_data[3][11:8]};  // CH3高
        4'd9:  response_data = ch_data[3][7:0];           // CH3低
        4'd10: response_data = {4'h0, ch_data[4][11:8]};  // CH4高
        4'd11: response_data = ch_data[4][7:0];           // CH4低
        
        4'd12: begin
            response_data = FRAME_TAIL;
        end
        
        default: response_data = 8'h00;
    endcase
end

always @(posedge clk) begin
    if (reset) begin
        main_state <= MAIN_IDLE;
        current_ch <= 3'd0;
        target_ch <= 3'd0;
        total_ch <= 3'd0;
        cmd_type <= 8'd0;
        resp_type <= 8'd0;
        tx_cnt <= 4'd0;
        tx_total <= 4'd0;
        tx_start <= 1'b0;
        tx_data <= 8'd0;
        stable_cnt <= 28'd0;
        measure_cnt <= 28'd0;
        tx_delay_cnt <= 8'd0;
        mux_sel <= 3'd0;
    end
    else begin
        tx_start <= 1'b0;
        
        case (main_state)
            MAIN_IDLE: begin
                current_ch <= 3'd0;
                tx_cnt <= 4'd0;
                
                if (rx_data_valid && rx_data == FRAME_HEAD) begin
                    main_state <= MAIN_GOT_AA;
                end
            end
            
            MAIN_GOT_AA: begin
                if (rx_data_valid) begin
                    cmd_type <= rx_data;
                    
                    if (rx_data == CMD_START_ALL) begin
                        main_state <= MAIN_GOT_CMD;
                        total_ch <= 3'd5;
                        resp_type <= RESP_ALL;
                        tx_total <= 4'd13;  // AA+81+10字节+55
                    end
                    else if (rx_data == CMD_START_ONE) begin
                        main_state <= MAIN_GOT_PARAM;
                        total_ch <= 3'd1;
                        resp_type <= RESP_ONE;
                        tx_total <= 4'd5;   // AA+82+2字节+55
                    end
                    else if (rx_data == CMD_QUERY) begin
                        main_state <= MAIN_GOT_CMD;
                        total_ch <= 3'd0;
                        resp_type <= RESP_ALL;
                        tx_total <= 4'd13;
                    end
                    else begin
                        main_state <= MAIN_IDLE;
                    end
                end
            end
            
            MAIN_GOT_PARAM: begin
                if (rx_data_valid) begin
                    if (rx_data < 8'd5) begin
                        target_ch <= rx_data[2:0];
                        main_state <= MAIN_GOT_CMD;
                    end
                    else begin
                        main_state <= MAIN_IDLE;
                    end
                end
            end
            
            // ========================================
            // GOT_CMD: 等待帧尾
            // ========================================
            MAIN_GOT_CMD: begin
                if (rx_data_valid) begin
                    if (rx_data == FRAME_TAIL) begin
                        if (total_ch == 3'd0) begin
                            // 查询命令，直接发送
                            main_state <= MAIN_PREP_SEND;
                        end
                        else begin
                            // 开始测量
                            current_ch <= 3'd0;
                            main_state <= MAIN_SET_CHANNEL;
                        end
                    end
                    else begin
                        // 帧尾错误
                        main_state <= MAIN_IDLE;
                    end
                end
            end
            
            // ========================================
            // SET_CHANNEL: 设置模拟开关
            // ========================================
            MAIN_SET_CHANNEL: begin
                if (cmd_type == CMD_START_ONE) begin
                    mux_sel <= target_ch;
                end
                else begin
                    mux_sel <= current_ch;
                end
                
                stable_cnt <= 28'd0;
                main_state <= MAIN_WAIT_STABLE;
            end
            
            // ========================================
            // WAIT_STABLE: 等待模拟开关稳定
            // ========================================
            MAIN_WAIT_STABLE: begin
                if (stable_cnt >= STABLE_TIME) begin
                    measure_cnt <= 28'd0;
                    main_state <= MAIN_WAIT_MEASURE;
                end
                else begin
                    stable_cnt <= stable_cnt + 28'd1;
                end
            end
            
            // ========================================
            // WAIT_MEASURE: 等待测量数据有效或超时
            // ========================================
            MAIN_WAIT_MEASURE: begin
                measure_cnt <= measure_cnt + 28'd1;
                
                if (measure_valid_posedge) begin
                    // 测量数据有效
                    main_state <= MAIN_STORE_DATA;
                end
                else if (measure_cnt >= MEASURE_TIMEOUT) begin
                    // 超时
                    main_state <= MAIN_STORE_DATA;
                end
            end
            
            // ========================================
            // STORE_DATA: 存储测量数据
            // ========================================
            MAIN_STORE_DATA: begin
                if (cmd_type == CMD_START_ONE) begin
                    ch_data[target_ch] <= measure_data;
                end
                else begin
                    ch_data[current_ch] <= measure_data;
                end
                
                main_state <= MAIN_NEXT_CHANNEL;
            end
            
            // ========================================
            // NEXT_CHANNEL: 判断是否测量下一个通道
            // ========================================
            MAIN_NEXT_CHANNEL: begin
                if (current_ch < total_ch - 1) begin
                    current_ch <= current_ch + 3'd1;
                    main_state <= MAIN_SET_CHANNEL;
                end
                else begin
                    // 所有通道测量完成
                    main_state <= MAIN_PREP_SEND;
                end
            end
            
            // ========================================
            // PREP_SEND: 准备发送
            // ========================================
            MAIN_PREP_SEND: begin
                tx_cnt <= 4'd0;
                main_state <= MAIN_SEND_BYTE;
            end
            
            // ========================================
            // SEND_BYTE: 发送一个字节
            // ========================================
            MAIN_SEND_BYTE: begin
                if (tx_cnt < tx_total) begin
                    if (!tx_busy) begin
                        // 启动发送当前字节
                        tx_start <= 1'b1;
                        tx_data <= response_data;
                        main_state <= MAIN_WAIT_TX;
                    end
                end
                else begin
                    // 发送完成
                    main_state <= MAIN_IDLE;
                end
            end
            
            // ========================================
            // WAIT_TX: 等待发送完成
            // ========================================
            MAIN_WAIT_TX: begin
                if (!tx_busy && tx_start == 1'b0) begin
                    tx_delay_cnt <= 8'd0;
                    main_state <= MAIN_DELAY;
                end
            end
            
            // ========================================
            // DELAY: 字节间延迟
            // ========================================
            MAIN_DELAY: begin
                if (tx_delay_cnt < 8'd10) begin
                    tx_delay_cnt <= tx_delay_cnt + 8'd1;
                end
                else begin
                    tx_cnt <= tx_cnt + 4'd1;
                    main_state <= MAIN_SEND_BYTE;
                end
            end
            
            default: main_state <= MAIN_IDLE;
        endcase
    end
end

endmodule