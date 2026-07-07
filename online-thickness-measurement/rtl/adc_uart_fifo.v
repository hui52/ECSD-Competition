`timescale 1ns / 1ps

//=============================================================================
// 模块: adc_uart_fifo
// 功能: ADC数据采集、FIFO缓存、与top模块握手
// 
// 工作流程:
// 1. done上升沿触发写入，3倍降采样后写入FIFO
// 2. 写满800个16位数据后停止写入
// 3. 输出16位数据给top模块，top负责拆成高低字节发送
// 4. 握手：等top发完一个16位数据后，再输出下一个
//=============================================================================

module adc_uart_fifo (
    input                   clk_wr,       // 写时钟 150MHz
    input                   clk_rd,       // 读时钟 50MHz
    input                   reset,
    
    input       [11:0]      adc_data_3,   // 12位ADC数据
    input                   done,         // 开始采集信号
    
    output      [11:0]      fifo_in_12,   // 调试用输出
    
    // 与top模块的握手接口
    output reg  [15:0]      fifo_rd_data_out, // 16位数据输出
    output reg              data_valid,       // 数据有效
    input                   data_req,         // top请求下一个数据
    input                   cnt_done          // 发送完成信号
);


localparam WRITE_CNT = 800;              // 写800个16位数据


wire    [15:0]  fifo_wr_data;
reg             fifo_wr_en;
wire    [15:0]  fifo_rd_data;
reg             fifo_rd_en;
wire            fifo_empty;
wire            fifo_full;
wire            rdfull;
wire    [10:0]  wrusedw;
wire            wrempty;
wire    [10:0]  rdusedw;



reg     [1:0]   cnt;                     // 降采样计数器
reg     [15:0]  fifo_in;
reg     [9:0]   wr_cnt;                  // 写计数器
reg             wr_active;               // 写激活标志
reg             done_d1, done_d2;
reg             wr_done;                 // 写完成标志


reg     [1:0]   rd_state;
reg             wr_done_sync1, wr_done_sync2, wr_done_sync3;
reg             data_req_d1;


localparam RD_IDLE      = 2'd0;   // 空闲，等待写完成
localparam RD_FIRST     = 2'd1;   // 读第一个数据
localparam RD_WAIT      = 2'd2;   // 等待数据有效
localparam RD_READY     = 2'd3;   // 数据就绪，等待top请求下一个



assign fifo_wr_data = {4'b0001, adc_data_3};
assign fifo_in_12   = fifo_in[11:0];


always @(posedge clk_wr) begin
    if (reset) begin
        done_d1 <= 1'b0;
        done_d2 <= 1'b0;
    end else begin
        done_d1 <= done;
        done_d2 <= done_d1;
    end
end

wire done_rise = done_d1 & ~done_d2;


always @(posedge clk_wr) begin
    if (reset) begin
        cnt        <= 2'd0;
        fifo_in    <= 16'd0;
        fifo_wr_en <= 1'b0;
    end 
    else if (!wr_active) begin
        cnt        <= 2'd0;
        fifo_in    <= 16'd0;
        fifo_wr_en <= 1'b0;
    end
    else if (cnt == 2'd2 && wr_active) begin
        cnt        <= 2'd0;
        fifo_in    <= fifo_wr_data;
        fifo_wr_en <= 1'b1;
    end
    else if (wr_active) begin
        cnt        <= cnt + 1'b1;
        fifo_wr_en <= 1'b0;
    end
end


always @(posedge clk_wr) begin
    if (reset) begin
        wr_active <= 1'b0;
        wr_cnt    <= 10'd0;
        wr_done   <= 1'b0;
    end else begin
        if (done_rise && !wr_active && !wr_done) begin
            wr_active <= 1'b1;
            wr_cnt    <= 10'd0;
            wr_done   <= 1'b0;
        end else if (wr_active) begin
            if (wr_cnt >= WRITE_CNT - 1) begin
                wr_active <= 1'b0;
                wr_done   <= 1'b1;
            end else if (!fifo_full && fifo_wr_en) begin
                wr_cnt <= wr_cnt + 1'b1;
            end
        end else if (cnt_done) begin
            wr_done <= 1'b0;
        end
    end
end

always @(posedge clk_rd) begin
    if (reset) begin
        wr_done_sync1 <= 1'b0;
        wr_done_sync2 <= 1'b0;
        wr_done_sync3 <= 1'b0;
    end else begin
        wr_done_sync1 <= wr_done;
        wr_done_sync2 <= wr_done_sync1;
        wr_done_sync3 <= wr_done_sync2;
    end
end

wire wr_done_rise = wr_done_sync2 & ~wr_done_sync3;


always @(posedge clk_rd) begin
    if (reset)
        data_req_d1 <= 1'b0;
    else
        data_req_d1 <= data_req;
end

wire data_req_rise = data_req & ~data_req_d1;


always @(posedge clk_rd) begin
    if (reset) begin
        rd_state         <= RD_IDLE;
        fifo_rd_en       <= 1'b0;
        fifo_rd_data_out <= 16'd0;
        data_valid       <= 1'b0;
    end else begin
        fifo_rd_en <= 1'b0;
        
        case (rd_state)
            //----------------------------------------------------------
            // 空闲：等待写完成
            //----------------------------------------------------------
            RD_IDLE: begin
                data_valid <= 1'b0;
                if (wr_done_rise) begin
                    rd_state <= RD_FIRST;
                end
            end
            
            //----------------------------------------------------------
            // 读第一个数据
            //----------------------------------------------------------
            RD_FIRST: begin
                if (!fifo_empty) begin
                    fifo_rd_en <= 1'b1;
                    rd_state   <= RD_WAIT;
                end
            end
            
            //----------------------------------------------------------
            // 等待FIFO数据有效（1拍延迟）
            //----------------------------------------------------------
            RD_WAIT: begin
                rd_state <= RD_READY;
            end
            
            //----------------------------------------------------------
            // 数据就绪：输出数据，等待top请求下一个
            //----------------------------------------------------------
            RD_READY: begin
                fifo_rd_data_out <= fifo_rd_data;
                data_valid       <= 1'b1;
                
                if (cnt_done) begin
                    // 发送完成，回到空闲
                    data_valid <= 1'b0;
                    rd_state   <= RD_IDLE;
                end else if (data_req_rise) begin
                    // top请求下一个数据
                    data_valid <= 1'b0;
                    if (!fifo_empty) begin
                        fifo_rd_en <= 1'b1;
                        rd_state   <= RD_WAIT;
                    end else begin
                        // FIFO空了
                        rd_state <= RD_IDLE;
                    end
                end
            end
            
            default: rd_state <= RD_IDLE;
        endcase
    end
end


dcfifo_16x800to8x1600 dcfifo_16x800to8x1600_inst(
    .wrclk      (clk_wr),
    .wrreq      (fifo_wr_en & ~fifo_full),
    .data       (fifo_in),
    .wrfull     (fifo_full),
    
    .rdclk      (clk_rd),
    .rdreq      (fifo_rd_en & ~fifo_empty),
    .q          (fifo_rd_data),
    .rdempty    (fifo_empty),
    
    .rdfull     (rdfull),
    .rdusedw    (rdusedw),
    .wrempty    (wrempty),
    .wrusedw    (wrusedw)
);

endmodule