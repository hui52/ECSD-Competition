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
    //
    // 修复说明（死锁根因）：
    //   原代码在 S_STOP 里，当 FIFO 暂时为空时执行
    //   "state <= S_IDLE" 但不清零 data_cnt。
    //   若此后 data_cnt == DATA_LIMIT，S_IDLE 的入口条件
    //   "data_cnt < DATA_LIMIT" 永远为 False，状态机
    //   死锁在 S_IDLE，整个采集链路停止，只有重启才能恢复。
    //
    // 修复方法：
    //   1. 将帧发送逻辑改为"先等 FIFO 非空再一次性发完整帧"
    //      的纯顺序流水，彻底消除 S_STOP 中途回 S_IDLE 的路径。
    //   2. S_IDLE 入口条件只检查 fifo_empty，不依赖 data_cnt，
    //      data_cnt 仅在帧内计数，帧尾发完统一清零。
    //   3. 增加 S_WAIT_DATA 状态：帧头已发但 FIFO 暂时空时
    //      在专用等待态挂起，而不是错误地回到 S_IDLE。
    //-------------------------------------------------------
    localparam S_IDLE      = 0;
    localparam S_HDR_START = 1;   // 发帧头 0xAA 起始位
    localparam S_HDR_DATA  = 2;   // 发帧头数据位
    localparam S_HDR_STOP  = 3;   // 发帧头停止位
    localparam S_READ      = 4;   // 读 FIFO（等一拍 dout 稳定）
    localparam S_START     = 5;   // 等 baud_tick，发数据起始位
    localparam S_DATA      = 6;   // 发 8 个数据位
    localparam S_STOP      = 7;   // 发停止位，计数，判断是否满帧
    localparam S_WAIT_DATA = 8;   // ★ 新增：帧中 FIFO 暂时空，等待
    localparam S_TLR_START = 9;   // 发帧尾 0xBB 起始位
    localparam S_TLR_DATA  = 10;  // 发帧尾数据位
    localparam S_TLR_STOP  = 11;  // 发帧尾停止位，整帧结束

    localparam DATA_LIMIT  = 800;

    reg [3:0]  state;
    reg [2:0]  bit_idx;
    reg [7:0]  tx_data_latched;
    reg [9:0]  data_cnt;        // 当前帧已发有效字节数，帧尾清零
    reg        header_sent;     // 帧头是否已发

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
                // 空闲：等 FIFO 有数据才启动，不再用 data_cnt 作门控
                // ★修复：去掉 data_cnt < DATA_LIMIT 的入口条件，
                //   data_cnt 只在帧内计数，与 S_IDLE 无关
                //--------------------------------------------
                S_IDLE: begin
                    uart_tx <= 1;
                    if (!fifo_empty) begin
                        if (!header_sent) begin
                            tx_data_latched <= 8'hAA;
                            state           <= S_HDR_START;
                        end else begin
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
                        uart_tx <= 0;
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
                        uart_tx <= 0;
                        state   <= S_DATA;
                        bit_idx <= 0;
                    end
                end

                //--------------------------------------------
                // 发送 8 个数据位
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
                // 停止位：计数，判断是否发够 800 字节
                // ★修复：FIFO 暂时空时跳 S_WAIT_DATA，不回 S_IDLE，
                //   data_cnt 保留，帧内状态完整保存
                //--------------------------------------------
                S_STOP: begin
                    if (baud_tick) begin
                        uart_tx  <= 1;
                        data_cnt <= data_cnt + 1;

                        if (data_cnt + 1 >= DATA_LIMIT) begin
                            // 满 800 字节，发帧尾
                            tx_data_latched <= 8'hBB;
                            state           <= S_TLR_START;
                        end else if (!fifo_empty) begin
                            // 还有数据，继续读
                            fifo_rd_en <= 1;
                            state      <= S_READ;
                        end else begin
                            // ★修复：FIFO 暂时空，在专用等待态挂起
                            //   原代码此处回 S_IDLE 不清 data_cnt，是死锁根因
                            state <= S_WAIT_DATA;
                        end
                    end
                end

                //--------------------------------------------
                // ★新增 S_WAIT_DATA：帧中途 FIFO 暂时空
                //   挂在此态等 FIFO 有数据，不清 data_cnt，
                //   不回 S_IDLE，帧继续发送
                //--------------------------------------------
                S_WAIT_DATA: begin
                    if (!fifo_empty) begin
                        fifo_rd_en <= 1;
                        state      <= S_READ;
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
                // 发送帧尾停止位，整帧完成
                // data_cnt 和 header_sent 在此处统一清零，
                // 确保任何路径都经过这里才重置计数
                //--------------------------------------------
                S_TLR_STOP: begin
                    if (baud_tick) begin
                        uart_tx     <= 1;
                        tx_done     <= 1;
                        data_cnt    <= 0;      // ★ 唯一的清零点
                        header_sent <= 0;
                        state       <= S_IDLE;
                    end
                end

                default: begin
                    state       <= S_IDLE;
                    data_cnt    <= 0;
                    header_sent <= 0;
                end
            endcase
        end
    end
endmodule