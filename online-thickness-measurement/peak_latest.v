module peak_latest
(
    input                           clk,
    input                           reset,
    input           [11:0]          data_in,    
    output          [11:0]          interval_1,
    output          [11:0]          interval_2,
    output          [11:0]          interval_3,
    output reg                      intervals_valid
);

    //==========================================================================
    // 参数定义
    //==========================================================================
    localparam                      FTHRESHOLD       = 12'h900;    
    localparam                      PEAK_THRESHOLD   = 12'h100; 
    localparam                      FCOUNT           = 14'd8000;       
    localparam                      OVER_WAIT_CYCLES = 12'd150;
    localparam                      WAIT_CYCLES      = 12'd150;
    localparam                      OVERLOAD_TH      = 12'hFE0;

    // 状态编码
    localparam      [2:0]           IDLE        = 3'b000;
    localparam      [2:0]           FTRIGGER_1  = 3'b001;
    localparam      [2:0]           FTRIGGER_2  = 3'b010;
    localparam      [2:0]           FTRIGGER_3  = 3'b011;
    localparam      [2:0]           DTRIGGER    = 3'b100;
    localparam      [2:0]           OVER_WAIT   = 3'b101;

    //==========================================================================
    // 信号声明
    //==========================================================================
    // 状态寄存器
    reg         [2:0]       state;
    reg         [2:0]       next_state;
    
    // 计数器
    reg         [13:0]      fcnt;
    reg         [11:0]      ovw_cnt;
    
    // 峰值时刻记录
    reg         [13:0]      fcnt_max_1;  
    reg         [13:0]      fcnt_max_2;
    reg         [13:0]      fcnt_max_3;
    reg         [13:0]      fcnt_max_4;
    
    // 峰值记录
    reg         [11:0]      peak_value;  
    reg         [11:0]      peak_value_1;
    reg         [11:0]      peak_value_2;
    reg         [11:0]      peak_value_3;
    reg         [11:0]      peak_value_4;
    
    // 峰值有效标志
    reg                     peak_1_valid;
    reg                     peak_2_valid;
    reg                     peak_3_valid;
    reg                     peak_4_valid;
    
    // 间隔寄存器
    reg         [11:0]      int_1_reg;
    reg         [11:0]      int_2_reg;
    reg         [11:0]      int_3_reg;
    
    // 输出寄存器
    reg         [11:0]      int_1;
    reg         [11:0]      int_2;
    reg         [11:0]      int_3;
    
    // 数据延迟
    reg         [11:0]      data_delay;  

    //==========================================================================
    // 控制信号（组合逻辑）
    //==========================================================================
    // 过载检测
    wire                    overload_detect;
    assign overload_detect = (data_delay > OVERLOAD_TH);
    
    // 超时检测
    wire                    timeout_detect;
    assign timeout_detect = (fcnt >= FCOUNT);
    
    // 峰值更新条件
    wire                    peak_update_cond;
    assign peak_update_cond = (data_in >= data_delay) && (data_in > peak_value);
    
    // 各状态峰值确认条件
    wire                    peak1_confirm;
    wire                    peak2_confirm;
    wire                    peak3_confirm;
    wire                    peak4_confirm;
    assign peak1_confirm = (peak_value >= (data_in + PEAK_THRESHOLD)) && (fcnt >= (fcnt_max_1 + WAIT_CYCLES));
    assign peak2_confirm = (peak_value >= (data_in + PEAK_THRESHOLD)) && (fcnt >= (fcnt_max_2 + WAIT_CYCLES));
    assign peak3_confirm = (peak_value >= (data_in + PEAK_THRESHOLD)) && (fcnt >= (fcnt_max_3 + WAIT_CYCLES));
    assign peak4_confirm = (peak_value >= (data_in + PEAK_THRESHOLD)) && (fcnt >= (fcnt_max_4 + WAIT_CYCLES));
    
    // 回退条件
    wire                    rollback_to_1_from_2;
    wire                    rollback_to_1_from_3;
    wire                    rollback_to_2_from_3;
    wire                    rollback_to_1_from_4;
    wire                    rollback_to_2_from_4;
    wire                    rollback_to_3_from_4;
    
    assign rollback_to_1_from_2 = (peak_value > peak_value_1);
    assign rollback_to_1_from_3 = (peak_value > peak_value_1);
    assign rollback_to_2_from_3 = (peak_value > peak_value_2) && !(peak_value > peak_value_1);
    assign rollback_to_1_from_4 = (peak_value > peak_value_1);
    assign rollback_to_2_from_4 = (peak_value > peak_value_2) && !(peak_value > peak_value_1);
    assign rollback_to_3_from_4 = (peak_value > peak_value_3) && !(peak_value > peak_value_2) && !(peak_value > peak_value_1);
    
    // 间隔计算
    wire        [11:0]      calc_int_1;
    wire        [11:0]      calc_int_2;
    wire        [11:0]      calc_int_3;
    assign calc_int_1 = fcnt_max_2 - fcnt_max_1;
    assign calc_int_2 = fcnt_max_3 - fcnt_max_2;
    assign calc_int_3 = fcnt_max_4 - fcnt_max_3;
    
    // OVER_WAIT 完成条件
    wire                    ovw_done;
    assign ovw_done = (ovw_cnt >= OVER_WAIT_CYCLES);

    //==========================================================================
    // 输出赋值
    //==========================================================================
    assign interval_1 = int_1;
    assign interval_2 = int_2;
    assign interval_3 = int_3;

    //==========================================================================
    // 第一段：状态寄存器（时序逻辑）
    //==========================================================================
    always @(posedge clk) begin
        if (reset)
            state <= IDLE;
        else
            state <= next_state;
    end

    //==========================================================================
    // 第二段：次态组合逻辑
    //==========================================================================
    always @(*) begin
        next_state = state;  // 默认保持当前状态
        
        case(state)
            IDLE: begin
                if (data_in >= FTHRESHOLD)
                    next_state = FTRIGGER_1;
            end
            
            FTRIGGER_1: begin
                if (overload_detect)
                    next_state = OVER_WAIT;
                else if (timeout_detect)
                    next_state = IDLE;
                else if (peak1_confirm)
                    next_state = FTRIGGER_2;
            end
            
            FTRIGGER_2: begin
                if (overload_detect)
                    next_state = OVER_WAIT;
                else if (timeout_detect)
                    next_state = IDLE;
                else if (rollback_to_1_from_2)
                    next_state = FTRIGGER_1;
                else if (peak2_confirm)
                    next_state = FTRIGGER_3;
            end
            
            FTRIGGER_3: begin
                if (overload_detect)
                    next_state = OVER_WAIT;
                else if (timeout_detect)
                    next_state = IDLE;
                else if (rollback_to_1_from_3)
                    next_state = FTRIGGER_1;
                else if (rollback_to_2_from_3)
                    next_state = FTRIGGER_2;
                else if (peak3_confirm)
                    next_state = DTRIGGER;
            end
            
            DTRIGGER: begin
                if (overload_detect)
                    next_state = OVER_WAIT;
                else if (timeout_detect)
                    next_state = IDLE;
                else if (rollback_to_1_from_4)
                    next_state = FTRIGGER_1;
                else if (rollback_to_2_from_4)
                    next_state = FTRIGGER_2;
                else if (rollback_to_3_from_4)
                    next_state = FTRIGGER_3;
                else if (peak4_confirm)
                    next_state = IDLE;
            end
            
            OVER_WAIT: begin
                if (ovw_done)
                    next_state = IDLE;
            end
            
            default: begin
                next_state = IDLE;
            end
        endcase
    end

    //==========================================================================
    // 第三段：输出和寄存器更新（时序逻辑）
    //==========================================================================
    
    //--------------------------------------------------------------------------
    // 数据延迟
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset)
            data_delay <= 12'd0;
        else
            data_delay <= data_in;
    end

    //--------------------------------------------------------------------------
    // 主计数器 fcnt
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            fcnt <= 14'd0;
        end
        else begin
            case(state)
                IDLE:       fcnt <= 14'd0;
                FTRIGGER_1: fcnt <= fcnt + 1'b1;
                FTRIGGER_2: fcnt <= fcnt + 1'b1;
                FTRIGGER_3: fcnt <= fcnt + 1'b1;
                DTRIGGER:   fcnt <= fcnt + 1'b1;
                OVER_WAIT:  fcnt <= fcnt + 1'b1;
                default:    fcnt <= 14'd0;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 过载等待计数器 ovw_cnt
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            ovw_cnt <= 12'd0;
        end
        else begin
            case(state)
                IDLE:       ovw_cnt <= 12'd0;
                OVER_WAIT:  ovw_cnt <= ovw_cnt + 1'b1;
                default:    ovw_cnt <= ovw_cnt;  // 其他状态保持
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 当前峰值 peak_value
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            peak_value <= 12'd0;
        end
        else begin
            case(state)
                IDLE: begin
                    peak_value <= 12'd0;
                end
                
                FTRIGGER_1: begin
                    if (overload_detect || timeout_detect)
                        peak_value <= 12'd0;
                    else if (peak1_confirm)
                        peak_value <= 12'd0;
                    else if (peak_update_cond)
                        peak_value <= data_in;
                end
                
                FTRIGGER_2: begin
                    if (overload_detect || timeout_detect)
                        peak_value <= 12'd0;
                    else if (rollback_to_1_from_2)
                        peak_value <= 12'd0;
                    else if (peak2_confirm)
                        peak_value <= 12'd0;
                    else if (peak_update_cond)
                        peak_value <= data_in;
                end
                
                FTRIGGER_3: begin
                    if (overload_detect || timeout_detect)
                        peak_value <= 12'd0;
                    else if (rollback_to_1_from_3 || rollback_to_2_from_3)
                        peak_value <= 12'd0;
                    else if (peak3_confirm)
                        peak_value <= 12'd0;
                    else if (peak_update_cond)
                        peak_value <= data_in;
                end
                
                DTRIGGER: begin
                    if (overload_detect || timeout_detect)
                        peak_value <= 12'd0;
                    else if (rollback_to_1_from_4 || rollback_to_2_from_4 || rollback_to_3_from_4)
                        peak_value <= 12'd0;
                    else if (peak4_confirm)
                        peak_value <= 12'd0;
                    else if (peak_update_cond)
                        peak_value <= data_in;
                end
                
                default: peak_value <= 12'd0;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 峰值时刻 fcnt_max_1
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            fcnt_max_1 <= 14'd0;
        end
        else begin
            case(state)
                IDLE: begin
                    fcnt_max_1 <= 14'd0;
                end
                
                FTRIGGER_1: begin
                    if (!overload_detect && !timeout_detect && !peak1_confirm && peak_update_cond)
                        fcnt_max_1 <= fcnt;
                end
                
                FTRIGGER_2: begin
                    if (rollback_to_1_from_2)
                        fcnt_max_1 <= 14'd0;
                end
                
                FTRIGGER_3: begin
                    if (rollback_to_1_from_3)
                        fcnt_max_1 <= 14'd0;
                end
                
                DTRIGGER: begin
                    if (rollback_to_1_from_4)
                        fcnt_max_1 <= 14'd0;
                end
                
                default: fcnt_max_1 <= fcnt_max_1;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 峰值时刻 fcnt_max_2
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            fcnt_max_2 <= 14'd0;
        end
        else begin
            case(state)
                IDLE: begin
                    fcnt_max_2 <= 14'd0;
                end
                
                FTRIGGER_2: begin
                    if (rollback_to_1_from_2)
                        fcnt_max_2 <= 14'd0;
                    else if (!overload_detect && !timeout_detect && !peak2_confirm && peak_update_cond)
                        fcnt_max_2 <= fcnt;
                end
                
                FTRIGGER_3: begin
                    if (rollback_to_1_from_3 || rollback_to_2_from_3)
                        fcnt_max_2 <= 14'd0;
                end
                
                DTRIGGER: begin
                    if (rollback_to_1_from_4 || rollback_to_2_from_4)
                        fcnt_max_2 <= 14'd0;
                end
                
                default: fcnt_max_2 <= fcnt_max_2;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 峰值时刻 fcnt_max_3
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            fcnt_max_3 <= 14'd0;
        end
        else begin
            case(state)
                IDLE: begin
                    fcnt_max_3 <= 14'd0;
                end
                
                FTRIGGER_3: begin
                    if (rollback_to_1_from_3 || rollback_to_2_from_3)
                        fcnt_max_3 <= 14'd0;
                    else if (!overload_detect && !timeout_detect && !peak3_confirm && peak_update_cond)
                        fcnt_max_3 <= fcnt;
                end
                
                DTRIGGER: begin
                    if (rollback_to_1_from_4 || rollback_to_2_from_4 || rollback_to_3_from_4)
                        fcnt_max_3 <= 14'd0;
                end
                
                default: fcnt_max_3 <= fcnt_max_3;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 峰值时刻 fcnt_max_4
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            fcnt_max_4 <= 14'd0;
        end
        else begin
            case(state)
                IDLE: begin
                    fcnt_max_4 <= 14'd0;
                end
                
                DTRIGGER: begin
                    if (rollback_to_1_from_4 || rollback_to_2_from_4 || rollback_to_3_from_4)
                        fcnt_max_4 <= 14'd0;
                    else if (!overload_detect && !timeout_detect && !peak4_confirm && peak_update_cond)
                        fcnt_max_4 <= fcnt;
                end
                
                default: fcnt_max_4 <= fcnt_max_4;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 峰值存储 peak_value_1 和 peak_1_valid
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            peak_value_1 <= 12'd0;
            peak_1_valid <= 1'b0;
        end
        else begin
            case(state)
                IDLE: begin
                    peak_value_1 <= 12'd0;
                    peak_1_valid <= 1'b0;
                end
                
                FTRIGGER_1: begin
                    if (!overload_detect && !timeout_detect && peak1_confirm) begin
                        peak_value_1 <= peak_value;
                        peak_1_valid <= 1'b1;
                    end
                end
                
                FTRIGGER_2: begin
                    if (rollback_to_1_from_2) begin
                        peak_value_1 <= 12'd0;
                        peak_1_valid <= 1'b0;
                    end
                end
                
                FTRIGGER_3: begin
                    if (rollback_to_1_from_3) begin
                        peak_value_1 <= 12'd0;
                        peak_1_valid <= 1'b0;
                    end
                end
                
                DTRIGGER: begin
                    if (rollback_to_1_from_4) begin
                        peak_value_1 <= 12'd0;
                        peak_1_valid <= 1'b0;
                    end
                end
                
                default: begin
                    peak_value_1 <= peak_value_1;
                    peak_1_valid <= peak_1_valid;
                end
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 峰值存储 peak_value_2 和 peak_2_valid
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            peak_value_2 <= 12'd0;
            peak_2_valid <= 1'b0;
        end
        else begin
            case(state)
                IDLE: begin
                    peak_value_2 <= 12'd0;
                    peak_2_valid <= 1'b0;
                end
                
                FTRIGGER_2: begin
                    if (rollback_to_1_from_2) begin
                        peak_value_2 <= 12'd0;
                        peak_2_valid <= 1'b0;
                    end
                    else if (!overload_detect && !timeout_detect && peak2_confirm) begin
                        peak_value_2 <= peak_value;
                        peak_2_valid <= 1'b1;
                    end
                end
                
                FTRIGGER_3: begin
                    if (rollback_to_1_from_3 || rollback_to_2_from_3) begin
                        peak_value_2 <= 12'd0;
                        peak_2_valid <= 1'b0;
                    end
                end
                
                DTRIGGER: begin
                    if (rollback_to_1_from_4 || rollback_to_2_from_4) begin
                        peak_value_2 <= 12'd0;
                        peak_2_valid <= 1'b0;
                    end
                end
                
                default: begin
                    peak_value_2 <= peak_value_2;
                    peak_2_valid <= peak_2_valid;
                end
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 峰值存储 peak_value_3 和 peak_3_valid
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            peak_value_3 <= 12'd0;
            peak_3_valid <= 1'b0;
        end
        else begin
            case(state)
                IDLE: begin
                    peak_value_3 <= 12'd0;
                    peak_3_valid <= 1'b0;
                end
                
                FTRIGGER_3: begin
                    if (rollback_to_1_from_3 || rollback_to_2_from_3) begin
                        peak_value_3 <= 12'd0;
                        peak_3_valid <= 1'b0;
                    end
                    else if (!overload_detect && !timeout_detect && peak3_confirm) begin
                        peak_value_3 <= peak_value;
                        peak_3_valid <= 1'b1;
                    end
                end
                
                DTRIGGER: begin
                    if (rollback_to_1_from_4 || rollback_to_2_from_4 || rollback_to_3_from_4) begin
                        peak_value_3 <= 12'd0;
                        peak_3_valid <= 1'b0;
                    end
                end
                
                default: begin
                    peak_value_3 <= peak_value_3;
                    peak_3_valid <= peak_3_valid;
                end
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 峰值存储 peak_value_4 和 peak_4_valid
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            peak_value_4 <= 12'd0;
            peak_4_valid <= 1'b0;
        end
        else begin
            case(state)
                IDLE: begin
                    peak_value_4 <= 12'd0;
                    peak_4_valid <= 1'b0;
                end
                
                DTRIGGER: begin
                    if (rollback_to_1_from_4 || rollback_to_2_from_4 || rollback_to_3_from_4) begin
                        peak_value_4 <= 12'd0;
                        peak_4_valid <= 1'b0;
                    end
                    else if (!overload_detect && !timeout_detect && peak4_confirm) begin
                        peak_value_4 <= peak_value;
                        peak_4_valid <= 1'b1;
                    end
                end
                
                default: begin
                    peak_value_4 <= peak_value_4;
                    peak_4_valid <= peak_4_valid;
                end
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 间隔寄存器 int_1_reg
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            int_1_reg <= 12'd0;
        end
        else begin
            case(state)
                IDLE: begin
                    int_1_reg <= 12'd0;
                end
                
                FTRIGGER_2: begin
                    if (!overload_detect && !timeout_detect && !rollback_to_1_from_2 && peak2_confirm)
                        int_1_reg <= calc_int_1;
                end
                
                default: int_1_reg <= int_1_reg;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 间隔寄存器 int_2_reg
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            int_2_reg <= 12'd0;
        end
        else begin
            case(state)
                IDLE: begin
                    int_2_reg <= 12'd0;
                end
                
                FTRIGGER_3: begin
                    if (!overload_detect && !timeout_detect && !rollback_to_1_from_3 && !rollback_to_2_from_3 && peak3_confirm)
                        int_2_reg <= calc_int_2;
                end
                
                default: int_2_reg <= int_2_reg;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 间隔寄存器 int_3_reg
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            int_3_reg <= 12'd0;
        end
        else begin
            case(state)
                IDLE: begin
                    int_3_reg <= 12'd0;
                end
                
                DTRIGGER: begin
                    if (!overload_detect && !timeout_detect && 
                        !rollback_to_1_from_4 && !rollback_to_2_from_4 && !rollback_to_3_from_4 && 
                        peak4_confirm)
                        int_3_reg <= calc_int_3;
                end
                
                default: int_3_reg <= int_3_reg;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 输出寄存器 int_1, int_2, int_3
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            int_1 <= 12'd0;
            int_2 <= 12'd0;
            int_3 <= 12'd0;
        end
        else begin
            case(state)
                FTRIGGER_1: begin
                    if (!overload_detect && timeout_detect) begin
                        if (int_1_reg != 12'd0) int_1 <= int_1_reg;
                        if (int_2_reg != 12'd0) int_2 <= int_2_reg;
                        if (int_3_reg != 12'd0) int_3 <= int_3_reg;
                    end
                end
                
                FTRIGGER_2: begin
                    if (!overload_detect && timeout_detect) begin
                        if (int_1_reg != 12'd0) int_1 <= int_1_reg;
                        if (int_2_reg != 12'd0) int_2 <= int_2_reg;
                        if (int_3_reg != 12'd0) int_3 <= int_3_reg;
                    end
                end
                
                FTRIGGER_3: begin
                    if (!overload_detect && timeout_detect) begin
                        if (int_1_reg != 12'd0) int_1 <= int_1_reg;
                        if (int_2_reg != 12'd0) int_2 <= int_2_reg;
                        if (int_3_reg != 12'd0) int_3 <= int_3_reg;
                    end
                end
                
                DTRIGGER: begin
                    if (!overload_detect && timeout_detect) begin
                        if (int_1_reg != 12'd0) int_1 <= int_1_reg;
                        if (int_2_reg != 12'd0) int_2 <= int_2_reg;
                        if (int_3_reg != 12'd0) int_3 <= int_3_reg;
                    end
                    else if (!overload_detect && !timeout_detect && 
                             !rollback_to_1_from_4 && !rollback_to_2_from_4 && !rollback_to_3_from_4 && 
                             peak4_confirm) begin
                        if (int_1_reg != 12'd0) int_1 <= int_1_reg;
                        if (int_2_reg != 12'd0) int_2 <= int_2_reg;
                        if (calc_int_3 != 12'd0) int_3 <= calc_int_3;
                    end
                end
                
                default: begin
                    int_1 <= int_1;
                    int_2 <= int_2;
                    int_3 <= int_3;
                end
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // 输出有效信号 intervals_valid
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            intervals_valid <= 1'b0;
        end
        else begin
            case(state)
                FTRIGGER_1: begin
                    if (!overload_detect && timeout_detect)
                        intervals_valid <= 1'b1;
                    else
                        intervals_valid <= 1'b0;
                end
                
                FTRIGGER_2: begin
                    if (!overload_detect && timeout_detect)
                        intervals_valid <= 1'b1;
                    else
                        intervals_valid <= 1'b0;
                end
                
                FTRIGGER_3: begin
                    if (!overload_detect && timeout_detect)
                        intervals_valid <= 1'b1;
                    else
                        intervals_valid <= 1'b0;
                end
                
                DTRIGGER: begin
                    if (!overload_detect && timeout_detect)
                        intervals_valid <= 1'b1;
                    else if (!overload_detect && !timeout_detect && 
                             !rollback_to_1_from_4 && !rollback_to_2_from_4 && !rollback_to_3_from_4 && 
                             peak4_confirm)
                        intervals_valid <= 1'b1;
                    else
                        intervals_valid <= 1'b0;
                end
                
                default: begin
                    intervals_valid <= 1'b0;
                end
            endcase
        end
    end

endmodule