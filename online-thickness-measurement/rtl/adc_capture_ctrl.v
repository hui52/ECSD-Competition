module adc_capture_ctrl (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [11:0] adc_data,
    input  wire        trigger_sig,  
    
    input  wire        fifo_full,
    input  wire        fifo_wrempty,
    output reg         fifo_wr_en,
    output reg  [7:0]  fifo_data_out
);

    //-------------------------------------------------------
    // 1. 触发信号边沿检测
    //-------------------------------------------------------
    reg trig_d1, trig_d2, trig_d3;
    
    always @(posedge clk) begin
        if (rst_n) begin
            trig_d1 <= 0;
            trig_d2 <= 0;
            trig_d3 <= 0;
        end else begin
            trig_d1 <= trigger_sig;
            trig_d2 <= trig_d1;
            trig_d3 <= trig_d2;
        end
    end
    
    wire trig_pos_edge = trig_d2 & ~trig_d3;

    //-------------------------------------------------------
    // 2. 降采样（3分频）取高 8 位
    //-------------------------------------------------------
    reg [1:0]  ds_cnt;
    reg        ds_valid;
    reg [7:0]  ds_data;

    always @(posedge clk) begin
        if (rst_n) begin
            ds_cnt   <= 0;
            ds_valid <= 0;
            ds_data  <= 0;
        end else begin
            if (ds_cnt == 2) begin
                ds_cnt   <= 0;
                ds_valid <= 1;
                ds_data  <= adc_data[11:4];
            end else begin
                ds_cnt   <= ds_cnt + 1;
                ds_valid <= 0;
            end
        end
    end

    //-------------------------------------------------------
    // 3. 采样状态机
    //
    // 修复说明：
    //   原代码 cap_cnt 是 reg[19:0]，在 S_IDLE 时不清零。
    //   若 uart_tx_ctrl 死锁导致 FIFO 长期不空，
    //   adc_capture_ctrl 会一直卡在 S_IDLE 等 fifo_wrempty。
    //   虽然这是连锁症状而非独立根因，但为增强鲁棒性：
    //   1. cap_cnt 改为在进入 S_CAPTURE 时清零（原代码正确），
    //      同时在 S_IDLE 也清零，防止异常累积
    //   2. 增加对 fifo_full 的防护：FIFO 满时暂停写入但不退出
    //      S_CAPTURE，等 FIFO 有空间继续，保证 800 点数据完整
    //-------------------------------------------------------
    localparam S_IDLE      = 0;
    localparam S_WAIT_TRIG = 1;
    localparam S_CAPTURE   = 2;

    reg [1:0]  state;
    reg [9:0]  cap_cnt;   // 800 点只需 10 位（原 20 位过宽，改为合适位宽）

    always @(posedge clk) begin
        if (rst_n) begin
            state         <= S_IDLE;
            fifo_wr_en    <= 0;
            fifo_data_out <= 0;
            cap_cnt       <= 0;
        end else begin
            fifo_wr_en <= 0;

            case (state)
                S_IDLE: begin
                    cap_cnt <= 0;   // ★修复：S_IDLE 里保持 cap_cnt 清零
                    if (fifo_wrempty) begin
                        state <= S_WAIT_TRIG;
                    end
                end

                S_WAIT_TRIG: begin
                    if (trig_pos_edge) begin
                        state   <= S_CAPTURE;
                        cap_cnt <= 0;
                    end
                end

                S_CAPTURE: begin
                    if (ds_valid) begin
                        if (cap_cnt < 800) begin
                            // ★修复：增加 fifo_full 防护，满时暂停写但不退出
                            if (!fifo_full) begin
                                fifo_wr_en    <= 1;
                                fifo_data_out <= ds_data;
                                cap_cnt       <= cap_cnt + 1;
                            end
                            // fifo_full 时 cap_cnt 不递增，等下一个 ds_valid 重试
                        end else begin
                            fifo_wr_en <= 0;
                            state      <= S_IDLE;
                        end
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule