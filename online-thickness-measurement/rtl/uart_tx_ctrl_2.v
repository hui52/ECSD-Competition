module uart_tx_ctrl_2 #(
    parameter CLK_FREQ  = 50_000_000,
    parameter BAUD_RATE = 921600
)(
    input  wire       clk,
    input  wire       rst_n,
    
    // FIFO 读接口
    input  wire       fifo_empty,
    input  wire [7:0] fifo_dout,
    output reg        fifo_rd_en,
    
    // UART TX
    output reg        uart_tx,
    output reg        tx_done 
);

    //-------------------------------------------------------
    // 串口波特率发生器
    //-------------------------------------------------------
    localparam BIT_PERIOD = CLK_FREQ / BAUD_RATE;
    
    reg [15:0] baud_cnt;
    wire       baud_tick;

    always @(posedge clk ) begin
        if (rst_n) baud_cnt <= 0;
        else if (baud_cnt >= BIT_PERIOD - 1) baud_cnt <= 0;
        else baud_cnt <= baud_cnt + 1;
    end
    
    assign baud_tick = (baud_cnt == 0);

    //-------------------------------------------------------
    // UART 发送状态机
    //-------------------------------------------------------
    localparam S_IDLE  = 0;
    localparam S_READ  = 1;
    localparam S_START = 2;
    localparam S_DATA  = 3;
    localparam S_STOP  = 4;

    reg [2:0] state;
    reg [2:0] bit_idx;
    reg [7:0] tx_data_latched;

    always @(posedge clk ) begin
        if (rst_n) begin
            state       <= S_IDLE;
            fifo_rd_en  <= 0;
            uart_tx     <= 1;
            bit_idx     <= 0;
            tx_data_latched <= 0;
            tx_done     <= 0;
        end else begin
            tx_done <= 0;

            case (state)
                S_IDLE: begin
                    uart_tx <= 1;
                    if (!fifo_empty) begin
                        fifo_rd_en <= 1;
                        state      <= S_READ;
                    end
                end

                S_READ: begin
                    fifo_rd_en <= 0;
                    state      <= S_START;
                end

                S_START: begin
                    tx_data_latched <= fifo_dout;
                    if (baud_tick) begin
                        uart_tx <= 0; 
                        state   <= S_DATA;
                        bit_idx <= 0;
                    end
                end

                S_DATA: begin
                    if (baud_tick) begin
                        uart_tx <= tx_data_latched[bit_idx];
                        if (bit_idx == 7) begin
                            bit_idx <= 0;
                            state   <= S_STOP;
                        end else begin
                            bit_idx <= bit_idx + 1;
                        end
                    end
                end

                S_STOP: begin
                    if (baud_tick) begin
                        uart_tx <= 1; // 停止位
                        state   <= S_IDLE;
                        if (fifo_empty) begin
                            tx_done <= 1; // 产生完成脉冲
                        end
                    end
                end
                
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule