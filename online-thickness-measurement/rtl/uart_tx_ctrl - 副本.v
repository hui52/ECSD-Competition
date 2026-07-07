module uart_tx_ctrl #(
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
    always @(posedge clk) begin
        if (rst_n) baud_cnt <= 0;
        else if (baud_cnt >= BIT_PERIOD - 1) baud_cnt <= 0;
        else baud_cnt <= baud_cnt + 1;
    end
    
    assign baud_tick = (baud_cnt == 0);

    //-------------------------------------------------------
    // UART 发送状态机
    //-------------------------------------------------------
    localparam S_IDLE      = 0;
    localparam S_READ      = 1;
    localparam S_START     = 2;
    localparam S_DATA      = 3;
    localparam S_STOP      = 4;
    localparam S_HDR_START = 5;  // 发送帧头 0xAA
    localparam S_HDR_DATA  = 6;
    localparam S_HDR_STOP  = 7;
    localparam S_TLR_START = 8;  // 发送帧尾 0xBB（计数满后）
    localparam S_TLR_DATA  = 9;
    localparam S_TLR_STOP  = 10;

    localparam DATA_LIMIT  = 800;

    reg [3:0]  state;
    reg [2:0]  bit_idx;
    reg [7:0]  tx_data_latched;
    reg [9:0]  data_cnt;        // 计数已发送的有效数据字节数（最大1023）
    reg        header_sent;     // 帧头是否已发送

    always @(posedge clk) begin
        if (rst_n) begin
            state           <= S_IDLE;
            fifo_rd_en      <= 0;
            uart_tx         <= 1;
            bit_idx         <= 0;
            tx_data_latched <= 0;
            tx_done         <= 0;
            data_cnt        <= 0;
            header_sent     <= 0;
        end else begin
            tx_done    <= 0;
            fifo_rd_en <= 0;

            case (state)
                //--------------------------------------------
                // 空闲：等待FIFO有数据，先发帧头
                //--------------------------------------------
                S_IDLE: begin
                    uart_tx <= 1;
                    if (!fifo_empty && data_cnt < DATA_LIMIT) begin
                        if (!header_sent) begin
                            // 准备发帧头 0xAA
                            tx_data_latched <= 8'hAA;
                            state           <= S_HDR_START;
                        end else begin
                            // 帧头已发，直接读数据
                            fifo_rd_en <= 1;
                            state      <= S_READ;
                        end
                    end
                end

                //--------------------------------------------
                // 发送帧头起始位
                //--------------------------------------------
                S_HDR_START: begin
                    if (baud_tick) begin
                        uart_tx <= 0;       // 起始位
                        state   <= S_HDR_DATA;
                        bit_idx <= 0;
                    end
                end

                //--------------------------------------------
                // 发送帧头数据位
                //--------------------------------------------
                S_HDR_DATA: begin
                    if (baud_tick) begin
                        uart_tx <= tx_data_latched[bit_idx];
                        if (bit_idx == 7) begin
                            bit_idx <= 0;
                            state   <= S_HDR_STOP;
                        end else begin
                            bit_idx <= bit_idx + 1;
                        end
                    end
                end

                //--------------------------------------------
                // 发送帧头停止位
                //--------------------------------------------
                S_HDR_STOP: begin
                    if (baud_tick) begin
                        uart_tx     <= 1;
                        header_sent <= 1;
                        // 帧头发完，开始读取第一个有效数据
                        fifo_rd_en  <= 1;
                        state       <= S_READ;
                    end
                end

                //--------------------------------------------
                // 读 FIFO（等一拍让 dout 稳定）
                //--------------------------------------------
                S_READ: begin
                    state <= S_START;
                end

                //--------------------------------------------
                // 锁存数据，等待 baud_tick 发起始位
                //--------------------------------------------
                S_START: begin
                    tx_data_latched <= fifo_dout;
                    if (baud_tick) begin
                        uart_tx <= 0;       // 起始位
                        state   <= S_DATA;
                        bit_idx <= 0;
                    end
                end

                //--------------------------------------------
                // 发送8个数据位
                //--------------------------------------------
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

                //--------------------------------------------
                // 停止位：计数+1，判断是否达到800
                //--------------------------------------------
                S_STOP: begin
                    if (baud_tick) begin
                        uart_tx  <= 1;
                        data_cnt <= data_cnt + 1;

                        if (data_cnt + 1 >= DATA_LIMIT) begin
                            // 已发够800个有效字节，接下来发帧尾
                            tx_data_latched <= 8'hBB;
                            state           <= S_TLR_START;
                        end else if (!fifo_empty) begin
                            // 还有数据，继续读
                            fifo_rd_en <= 1;
                            state      <= S_READ;
                        end else begin
                            // FIFO暂时为空，回到IDLE等待
                            state <= S_IDLE;
                        end
                    end
                end

                //--------------------------------------------
                // 发送帧尾起始位
                //--------------------------------------------
                S_TLR_START: begin
                    if (baud_tick) begin
                        uart_tx <= 0;
                        state   <= S_TLR_DATA;
                        bit_idx <= 0;
                    end
                end

                //--------------------------------------------
                // 发送帧尾数据位
                //--------------------------------------------
                S_TLR_DATA: begin
                    if (baud_tick) begin
                        uart_tx <= tx_data_latched[bit_idx];
                        if (bit_idx == 7) begin
                            bit_idx <= 0;
                            state   <= S_TLR_STOP;
                        end else begin
                            bit_idx <= bit_idx + 1;
                        end
                    end
                end

                //--------------------------------------------
                // 发送帧尾停止位，整帧结束
                //--------------------------------------------
                S_TLR_STOP: begin
                    if (baud_tick) begin
                        uart_tx     <= 1;
                        tx_done     <= 1;   // 整帧发送完成脉冲
                        // 重置计数与帧头标志，准备下一帧
                        data_cnt    <= 0;
                        header_sent <= 0;
                        state       <= S_IDLE;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end
endmodule

