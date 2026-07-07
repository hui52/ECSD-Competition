module mode_selector
(
    input                       clk,
    input                       reset,
    input                       data_valid,
    input       [11:0]          data_in,
    output reg  [11:0]          mode_value,
    output reg                  mode_valid,
    output reg                  mode_update
);

    //==========================================================================
    // 参数定义
    //==========================================================================
    localparam DATA_COUNT = 20;
    localparam TOLERANCE  = 12'd5;
    
    // 状态定义
    localparam COLLECT    = 3'b000;
    localparam INIT_COUNT = 3'b001;    // 新增：初始化计数阶段
    localparam COUNT      = 3'b010;
    localparam COUNT_LAST = 3'b011;
    localparam COMPARE    = 3'b100;
    localparam NEXT_I     = 3'b101;    // 新增：准备下一个 i
    localparam OUTPUT     = 3'b110;

    //==========================================================================
    // 寄存器定义
    //==========================================================================
    reg [2:0]   state;
    
    reg         data_valid_d;
    wire        data_valid_posedge;
    
    reg [11:0]  data_array [0:DATA_COUNT-1];
    reg [4:0]   data_count;
    
    reg [4:0]   i_idx;
    reg [4:0]   j_idx;
    reg [4:0]   similar_count;
    reg [4:0]   max_count;
    reg [11:0]  max_value;
    
    reg [11:0]  current_val_i;
    reg [11:0]  current_val_j;

    //==========================================================================
    // 边沿检测逻辑
    //==========================================================================
    always @(posedge clk) begin
        if (reset) begin
            data_valid_d <= 1'b0;
        end
        else begin
            data_valid_d <= data_valid;
        end
    end
    
    assign data_valid_posedge = data_valid && (~data_valid_d);
    
    //==========================================================================
    // 组合逻辑：差值计算和相似性判断
    //==========================================================================
    wire [11:0] diff;
    wire        is_similar;
    
    assign diff = (current_val_i >= current_val_j) ? 
                  (current_val_i - current_val_j) : 
                  (current_val_j - current_val_i);
    assign is_similar = (diff <= TOLERANCE);

    //==========================================================================
    // 主状态机
    //==========================================================================
    integer k;
    
    always @(posedge clk) begin
        if (reset) begin
            state         <= COLLECT;
            data_count    <= 5'd0;
            i_idx         <= 5'd0;
            j_idx         <= 5'd0;
            similar_count <= 5'd0;
            max_count     <= 5'd0;
            max_value     <= 12'd0;
            current_val_i <= 12'd0;
            current_val_j <= 12'd0;
            mode_value    <= 12'd0;
            mode_valid    <= 1'b0;
            mode_update   <= 1'b0;
            for (k = 0; k < DATA_COUNT; k = k + 1) begin
                data_array[k] <= 12'd0;
            end
        end
        else begin
            mode_update <= 1'b0;
            
            case (state)
                //--------------------------------------------------------------
                // COLLECT: 收集数据
                //--------------------------------------------------------------
                COLLECT: begin
                    if (data_valid_posedge && data_in != 12'd0) begin
                        data_array[data_count] <= data_in;
                        
                        if (data_count == DATA_COUNT - 1) begin
                            data_count    <= 5'd0;
                            i_idx         <= 5'd0;
                            j_idx         <= 5'd0;
                            similar_count <= 5'd0;
                            max_count     <= 5'd0;
                            max_value     <= 12'd0;
                            state         <= INIT_COUNT;
                        end
                        else begin
                            data_count <= data_count + 5'd1;
                        end
                    end
                end
                
                //--------------------------------------------------------------
                // INIT_COUNT: 等待数组写入完成，读取初始值
                //--------------------------------------------------------------
                INIT_COUNT: begin
                    // 此时 data_array 的写入已经完成
                    current_val_i <= data_array[0];
                    current_val_j <= data_array[0];
                    state         <= COUNT;
                end
                
                //--------------------------------------------------------------
                // COUNT: 统计相似数量
                //--------------------------------------------------------------
                COUNT: begin
                    // 累加相似计数（使用上一周期锁存的值进行比较）
                    if (is_similar) begin
                        similar_count <= similar_count + 5'd1;
                    end
                    
                    if (j_idx < DATA_COUNT - 1) begin
                        j_idx <= j_idx + 5'd1;
                        // 预读取下一个 j 的值
                        current_val_j <= data_array[j_idx + 1];
                    end
                    else begin
                        state <= COUNT_LAST;
                    end
                end
                
                //--------------------------------------------------------------
                // COUNT_LAST: 等待最后一次 similar_count 更新完成
                //--------------------------------------------------------------
                COUNT_LAST: begin
                    state <= COMPARE;
                end
                
                //--------------------------------------------------------------
                // COMPARE: 比较并更新最大值
                //--------------------------------------------------------------
                COMPARE: begin
                    if (similar_count > max_count) begin
                        max_count <= similar_count;
                        max_value <= current_val_i;
                    end
                    else if (similar_count == max_count && current_val_i < max_value) begin
                        max_value <= current_val_i;
                    end
                    
                    if (i_idx == DATA_COUNT - 1) begin
                        state <= OUTPUT;
                    end
                    else begin
                        i_idx <= i_idx + 5'd1;
                        state <= NEXT_I;
                    end
                end
                
                //--------------------------------------------------------------
                // NEXT_I: 准备下一轮计数
                //--------------------------------------------------------------
                NEXT_I: begin
                    j_idx         <= 5'd0;
                    similar_count <= 5'd0;
                    // 读取新的 i 和 j 值（此时 i_idx 已更新）
                    current_val_i <= data_array[i_idx];
                    current_val_j <= data_array[0];
                    state         <= COUNT;
                end
                
                //--------------------------------------------------------------
                // OUTPUT: 输出众数结果
                //--------------------------------------------------------------
                OUTPUT: begin
                    mode_value  <= max_value;
                    mode_valid  <= 1'b1;
                    mode_update <= 1'b1;
                    state       <= COLLECT;
                end
                
                //--------------------------------------------------------------
                // default
                //--------------------------------------------------------------
                default: begin
                    state <= COLLECT;
                end
            endcase
        end
    end

endmodule