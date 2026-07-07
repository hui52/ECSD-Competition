
module filter2 (
input wire clk,
input wire rst_n,
input wire done,
input wire [11:0] data_in,
output reg [11:0] data_out
);

// 定义常量
parameter SAMPLE_COUNT = 5'd20;

// 内部信号定义
reg [11:0] buffer [0:19];     // 存储10个数据的寄存器组
reg [3:0]  cnt;              // 计数器，记录当前采集了多少个数据
reg        done_d1;          // 用于检测done信号的上升沿

// 众数计算相关的变量
integer i, j;
reg [3:0]  current_count;    // 当前数字出现的次数
reg [3:0]  max_count;        // 记录到的最大出现次数
reg [11:0] mode_value;       // 记录到的众数值

// 临时变量用于比较（修复原代码在always块内定义的语法错误）
reg [11:0] val_i;
reg [11:0] val_j;

// --------------------------------------------------
// 1. 边沿检测逻辑
// --------------------------------------------------
always @(posedge clk ) begin
    if (rst_n) begin
        done_d1 <= 1'b0;
    end else begin
        done_d1 <= done;
    end
end

wire done_pos = done && (!done_d1); // done信号的上升沿

// --------------------------------------------------
// 2. 数据采集逻辑
// --------------------------------------------------
always @(posedge clk ) begin
    if (rst_n) begin
        cnt <= 4'd0;
        // 复位buffer
        for (i = 0; i < 20; i = i + 1) begin
            buffer[i] <= 12'd0;
        end
    end else begin
        if (done_pos) begin
            buffer[cnt] <= data_in; // 将数据存入当前索引位置
            
            if (cnt == SAMPLE_COUNT - 1) begin
                cnt <= 4'd0; // 采集满10个，计数器归零，准备下一轮
            end else begin
                cnt <= cnt + 1'b1;
            end
        end
    end
end

// --------------------------------------------------
// 3. 众数查找与输出更新逻辑
// --------------------------------------------------
always @(posedge clk ) begin
    if (rst_n) begin
        data_out <= 12'd0;
    end else begin
        // 当刚刚采集完第10个数据 (cnt即将回绕)
        if (done_pos && (cnt == SAMPLE_COUNT - 1)) begin
            
            // --- 组合逻辑算法开始：寻找众数 ---
            max_count = 0;
            // 默认取第一个有效数据（如果是第10个数据就是data_in，否则是buffer[0]）
            // 这样可以避免默认值是0导致的逻辑问题
            mode_value = buffer[0]; 
            
            for (i = 0; i < 20; i = i + 1) begin
                current_count = 0;
                
                // 确定外层比较值 val_i
                if (i == 19) val_i = data_in; 
                else val_i = buffer[i];

                // 统计 val_i 在数组中出现的次数
                for (j = 0; j < 20; j = j + 1) begin
                    // 确定内层比较值 val_j
                    if (j == 19) val_j = data_in; 
                    else val_j = buffer[j];

                    if (val_i == val_j) begin
                        current_count = current_count + 1;
                    end
                end

                // 更新最大次数和众数
                if (current_count > max_count) begin
                    max_count = current_count;
                    mode_value = val_i;
                end
            end
            // --- 算法结束 ---

            // *** 新增逻辑：如果众数为0，保持 data_out 不变 ***
            if (mode_value != 12'd0) begin
                data_out <= mode_value;
            end
            // else 分支隐含：data_out <= data_out; (保持原值)
        end
    end
end

endmodule
