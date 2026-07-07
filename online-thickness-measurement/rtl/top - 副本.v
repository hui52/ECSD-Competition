`timescale 1ns / 1ps

module top(
    input               clk,
    input               reset,
    input               tx_ena,
    input   [15:0]      interval,
    output              uart_txd,
    output              cnt_done
    
);

parameter         CLK_FREQ = 50000000;
parameter         BAUD_RATE = 921600;
parameter         DATA_WIDTH = 8;
parameter         STOP_WIDTH = 1;
parameter         CHACK_TYPE = 0;

wire    [15:0]  data_cnt;



wire                        uart_tx_en;
wire    [DATA_WIDTH-1:0]    uart_tx_data;
wire                        uart_tx_busy;

reg     [DATA_WIDTH-1:0]    wr_data;
reg                         wr_en;


reg     [15:0]              interval_latch;


reg     [2:0]               state;
localparam IDLE      = 3'd0;
localparam LATCH     = 3'd1;  // 锁存数据
localparam SEND_HIGH = 3'd2;  // 发送高字节
localparam SEND_LOW  = 3'd3;  // 发送低字节
localparam WAIT      = 3'd4;  // 等待（如果需要延时）

reg     [31:0]              delay;


always @(posedge clk) begin
    if(reset) begin
        state          <= IDLE;
        wr_en          <= 1'b0;
        wr_data        <= 8'd0;
        interval_latch <= 16'd0;
        delay          <= 32'd0;
    end
    else begin
        case(state)
            IDLE: begin
                wr_en <= 1'b0;
                delay <= 32'd0;
                // 修改：增加 ~cnt_done 条件，当cnt_done为高时不再响应tx_ena
                if(tx_ena && ~cnt_done) begin
                    // 锁存当前数据
                    interval_latch <= interval;
                    state <= LATCH;
                end
            end
            
            LATCH: begin
                // 准备发送高字节
                wr_data <= interval_latch[15:8];
                wr_en   <= 1'b1;
                state   <= SEND_HIGH;
            end
            
            SEND_HIGH: begin
                // 高字节已写入FIFO（wr_en保持1个周期）
                // 准备发送低字节
                wr_data <= interval_latch[7:0];
                wr_en   <= 1'b1;  // 继续保持写使能
                state   <= SEND_LOW;
            end
            
            SEND_LOW: begin
                // 低字节已写入FIFO
                wr_en <= 1'b0;
                state <= IDLE;
            end
            
            WAIT: begin
                // 可选的延时等待
                // 如果不需要延时，可以直接: state <= IDLE;
                if(delay >= 32'd10000000) begin
                    state <= IDLE;
                end
                else begin
                    delay <= delay + 1'b1;
                end
            end
            
            default: begin
                state <= IDLE;
                wr_en <= 1'b0;
            end
        endcase
    end
end

uart_tx #(
    .CLK_FREQ(CLK_FREQ),
    .BAUD_RATE(BAUD_RATE),
    .DATA_WIDTH(DATA_WIDTH),
    .STOP_WIDTH(STOP_WIDTH),
    .CHACK_TYPE(CHACK_TYPE)
) uart_tx_inst (
    .clk          (clk),
    .reset        (reset),
    .uart_txd     (uart_txd),
    .uart_tx_en   (uart_tx_en),
    .uart_tx_data (uart_tx_data),
    .uart_tx_busy (uart_tx_busy),
    
    .data_cnt     (data_cnt),        // 发送数据计数器
	.cnt_done     (cnt_done)         // 计数完成标志
);

uart_send uart_send_inst (
    .clk          (clk),
    .reset        (reset),
    .wr_en        (wr_en),
    .wr_data      (wr_data),
    .uart_tx_en   (uart_tx_en),
    .uart_tx_data (uart_tx_data),
    .uart_tx_busy (uart_tx_busy)
);

endmodule