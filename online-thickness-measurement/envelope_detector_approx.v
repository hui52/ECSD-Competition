module envelope_detector_approx (
    input  wire        clk,
    input  wire        rst_n,
    input  wire signed [11:0] i_in, // 12-bit signed input
    input  wire signed [11:0] q_in, // 12-bit signed input
    output reg  [12:0] env_out      // Output width = Input + 1 bit to prevent overflow
);

    // 1. 取绝对值 (Abs)
    // 注意：负数取反加一。为了防止 -2048 取绝对值溢出，这里用 13 位中间变量
    reg [12:0] abs_i, abs_q;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            abs_i <= 0;
            abs_q <= 0;
        end else begin
            abs_i <= (i_in[11]) ? (~{{1'b0}, i_in} + 1'b1) : {1'b0, i_in};
            abs_q <= (q_in[11]) ? (~{{1'b0}, q_in} + 1'b1) : {1'b0, q_in};
        end
    end

    // 2. 比较大小 (Max/Min)
    reg [12:0] max_val, min_val;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            max_val <= 0;
            min_val <= 0;
        end else begin
            if (abs_i > abs_q) begin
                max_val <= abs_i;
                min_val <= abs_q;
            end else begin
                max_val <= abs_q;
                min_val <= abs_i;
            end
        end
    end

    // 3. 计算近似值 (Max + 0.375 * Min)
    // 0.375 = 1/4 + 1/8，即 (Min >> 2) + (Min >> 3)
    // 这种系数比单纯的 Max + 0.5*Min 精度更高，误差通常 < 5%
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            env_out <= 0;
        end else begin
            // 如果追求极致省资源，可以改成: env_out <= max_val + (min_val >> 1);
            env_out <= max_val + (min_val >> 2) + (min_val >> 3);
        end
    end

endmodule