module abs_moving_average #(
    parameter DATA_WIDTH = 12,      // 输入数据位宽 (ADC位数)
    parameter WINDOW_LOG2 = 5       // 窗口长度的对数 (5 对应 2^5 = 32个点)
)(
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire signed [DATA_WIDTH-1:0] data_in,   // 原始带符号数据 (来自FIR或ADC)
    output wire        [DATA_WIDTH-1:0] envelope_out // 输出无符号包络数据
);

    // 计算窗口长度，例如 1 << 5 = 32
    localparam WINDOW_SIZE = 1 << WINDOW_LOG2;
    
    // 累加器位宽 = 输入位宽 + 窗口对数 (防止溢出)
    // 例如 12bit + 5bit = 17bit
    localparam SUM_WIDTH = DATA_WIDTH + WINDOW_LOG2;

    // ------------------------------------------------------
    // 第一步：取绝对值 (Pipelined)
    // ------------------------------------------------------
    reg [DATA_WIDTH-1:0] abs_data;
    
    always @(posedge clk ) begin
        if (rst_n) begin
            abs_data <= 0;
        end else begin
            // 如果是负数，取反加一；如果是正数，保持不变
            // 注意：最小负数取绝对值可能会溢出，但在包络检测中通常忽略这1LSB的误差
            if (data_in[DATA_WIDTH-1])
                abs_data <= ~data_in + 1'b1;
            else
                abs_data <= data_in;
        end
    end

    // ------------------------------------------------------
    // 第二步：移位寄存器 (Delay Line)
    // 用于保存窗口之前的旧数据，以便从累加器中减去
    // ------------------------------------------------------
    reg [DATA_WIDTH-1:0] shift_reg [0:WINDOW_SIZE-1];
    integer i;

    always @(posedge clk ) begin
        if (rst_n) begin
            for (i = 0; i < WINDOW_SIZE; i = i + 1) begin
                shift_reg[i] <= 0;
            end
        end else begin
            // 数据移入
            shift_reg[0] <= abs_data;
            // 移位操作 (综合器通常会优化为 Block RAM 或 SRL)
            for (i = 1; i < WINDOW_SIZE; i = i + 1) begin
                shift_reg[i] <= shift_reg[i-1];
            end
        end
    end

    // 获取即将移出窗口的最旧数据
    wire [DATA_WIDTH-1:0] data_to_sub = shift_reg[WINDOW_SIZE-1];

    // ------------------------------------------------------
    // 第三步：滑动累加器 (Accumulator)
    // 新的平均值 = 旧总和 + 新数据 - 最旧数据
    // ------------------------------------------------------
    reg [SUM_WIDTH-1:0] sum_reg;

    always @(posedge clk ) begin
        if (rst_n) begin
            sum_reg <= 0;
        end else begin
            // 核心公式：Sum = Sum + New - Old
            sum_reg <= sum_reg + abs_data - data_to_sub;
        end
    end

    // ------------------------------------------------------
    // 第四步：输出缩放 (除法变移位)
    // ------------------------------------------------------
    // 因为窗口是 2^N，所以除法就是右移 N 位
    assign envelope_out = sum_reg[SUM_WIDTH-1 : WINDOW_LOG2];

endmodule