module adc_capture_ctrl_2 (
    input  wire        clk,
    input  wire        rst_n,        // 注意：根据你之前的代码逻辑，这里似乎是高电平复位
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
    
    always @(posedge clk ) begin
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
    // 2. 数据处理 (修改：去除降采样，直接截取高8位)
    //-------------------------------------------------------
    // 之前这里有 ds_cnt 计数器，现在不需要了，直接打一拍输出
    reg [7:0]  process_data; 

    always @(posedge clk ) begin
        if (rst_n) begin
            process_data <= 0;
        end else begin
            // 直接取 12位数据的高8位 [11:4]
            process_data <= adc_data[11:4]; 
        end
    end

    //-------------------------------------------------------
    // 3. 采集状态机 (修改：计数器扩大，目标改为8000)
    //-------------------------------------------------------
    localparam S_IDLE      = 0;
    localparam S_WAIT_TRIG = 1;
    localparam S_CAPTURE   = 2;

    reg [1:0]  state;
    
    // 修改：8000 需要 13位宽 (2^13 = 8192)
    reg [12:0] cap_cnt; 

    always @(posedge clk ) begin
        if (rst_n) begin
            state         <= S_IDLE;
            fifo_wr_en    <= 0;
            fifo_data_out <= 0;
            cap_cnt       <= 0;
        end else begin
            fifo_wr_en <= 0; // 默认拉低

            case (state)
                S_IDLE: begin
                    // 等待 FIFO 之前的写操作被取走（即等待串口发完上一波）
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
                    // 修改：目标改为 8000 个点
                    if (cap_cnt < 8000) begin
                        // 只要 FIFO 没满就一直写
                        if (!fifo_full) begin
                            fifo_wr_en    <= 1;
                            fifo_data_out <= process_data;
                            cap_cnt       <= cap_cnt + 1;
                        end
                        // 如果 FIFO 满了，这里会暂停计数等待（根据需求也可设计为溢出丢弃）
                    end else begin
                        // 8000个点采集完毕
                        fifo_wr_en <= 0;
                        state      <= S_IDLE; 
                    end
                end
                
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule



