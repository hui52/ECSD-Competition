module signal_delay #(
    parameter DATA_WIDTH   = 12,  // 数据位宽，根据你的ADC或信号位宽修改
    parameter DELAY_CYCLES = 15   // 延时周期数，这里设为15
)(
    input  wire                    clk,      // 时钟
    input  wire                    rst_n,    // 复位（低电平有效）
    input  wire [DATA_WIDTH-1:0]   din,      // 输入数据
    output wire [DATA_WIDTH-1:0]   dout      // 延时后的输出数据
);

    // 定义一个二维寄存器数组作为移位寄存器
    // 深度为 DELAY_CYCLES，宽度为 DATA_WIDTH
    reg [DATA_WIDTH-1:0] shift_reg [0:DELAY_CYCLES-1];
    
    integer i;

    always @(posedge clk ) begin
        if (rst_n) begin
            // 复位时清空所有寄存器
            for (i = 0; i < DELAY_CYCLES; i = i + 1) begin
                shift_reg[i] <= {DATA_WIDTH{1'b0}};
            end
        end
        else begin
            // 移位操作
            // 1. 将新数据存入数组的第0个位置
            shift_reg[0] <= din;
            
            // 2. 将其余数据向后移动一位
            for (i = 1; i < DELAY_CYCLES; i = i + 1) begin
                shift_reg[i] <= shift_reg[i-1];
            end
        end
    end

    // 输出连接到移位寄存器的最后一个位置
    assign dout = shift_reg[DELAY_CYCLES-1];

endmodule