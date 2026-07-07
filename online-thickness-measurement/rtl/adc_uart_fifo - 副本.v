`timescale 1ns / 1ps

module adc_uart_fifo (
    input                   clk,
    input                   clk_wr,       // 写时钟 150MHz
    input                   clk_rd,       // 读时钟 50MHz
    input                   reset,
    output      [11:0]      fifo_in_12,
    input       [11:0]      adc_data_3,   // 12位ADC数据
    input                   done,         // 开始采集信号
    
    //output reg              uart_txd,     // 串口发送
    output      [15:0]      fifo_rd_data,    
    
    output      reg         fifo_rd_en
);


localparam WRITE_CNT = 800;              // 写800个数据
localparam BAUD_DIV  = 55;               // 50MHz / 921600 ≈ 55


// FIFO信号
wire    [15:0]     fifo_wr_data;
reg             fifo_wr_en;
//wire    [7:0]      fifo_rd_data;
//reg             fifo_rd_en;
wire            fifo_empty;
wire            fifo_full;
wire            rdfull;
wire    [7:0]   wrusedw;
wire            wrempty;
wire    [6:0]   rdusedw;

reg     [3:0]   cnt;
reg     [15:0]  fifo_in;

assign fifo_wr_data = {4'b0001,adc_data_3};

always @(posedge clk_wr) begin
    if (reset) begin
        cnt <= 'd0;
        fifo_in <= 'd0;
        fifo_wr_en <= 'b0;
    end 
    else if(!wr_active) begin
        cnt <= 'd0;
        fifo_in <= 'd0;
        fifo_wr_en <= 'b0;
    end
    else if((cnt == 'd2)&&(wr_active)) begin
        cnt <= 'd0;
        fifo_in <= fifo_wr_data;
        fifo_wr_en <= 'b1;
    end
    
    else if(wr_active) begin
        cnt <= cnt + 'b1;
        fifo_in <= fifo_in;
        fifo_wr_en <= 'b0;
    end
end

assign    fifo_in_12  = fifo_in[11:0];

// 写控制
reg [9:0]   wr_cnt;
reg         wr_active;
reg         done_d1, done_d2;

// 读和发送控制
reg [2:0]   state;
reg [7:0]   tx_data;
reg [3:0]   bit_cnt;
reg [4:0]   baud_cnt;

localparam IDLE     = 3'd0;
localparam RD_REQ   = 3'd1;
localparam RD_WAIT  = 3'd2;
localparam TX_START = 3'd3;
localparam TX_DATA_1  = 3'd4;
localparam TX_STOP  = 3'd5;

always @(posedge clk_wr) begin
    if (reset) begin
        done_d1 <= 0;
        done_d2 <= 0;
    end else begin
        done_d1 <= done;
        done_d2 <= done_d1;
    end
end

wire done_rise = done_d1 & ~done_d2;

always @(posedge clk_wr) begin
    if (reset) begin
        wr_active  <= 0;
        wr_cnt     <= 0;
    end else begin
        if (done_rise && !wr_active) begin
            wr_active  <= 1;
            wr_cnt     <= 0;
        end else if (wr_active) begin
            if (wr_cnt >= WRITE_CNT - 1) begin
                wr_active  <= 0;
                
            end else if ((!fifo_full) &&    (fifo_wr_en == 'b1)) begin 
                wr_cnt <= wr_cnt + 'b1;
            end
        end 
    end
end


/*always @(posedge clk_rd) begin
    if (reset) begin
        state      <= IDLE;
        //fifo_rd_en <= 0;
        tx_data    <= 0;
        bit_cnt    <= 0;
        baud_cnt   <= 0;
        uart_txd   <= 1;  // 空闲高电平
    end else begin
        case (state)
            IDLE: begin
                uart_txd <= 1;
                //if (!fifo_empty) begin
                    //fifo_rd_en <= 1;
                    state <= RD_REQ;
                //end
            end
            
            RD_REQ: begin
               //fifo_rd_en <= 0;
                state <= RD_WAIT;
            end
            
            RD_WAIT: begin
                tx_data  <= fifo_rd_data;
                baud_cnt <= 0;
                state    <= TX_START;
            end
            
            TX_START: begin  // 发送起始位
                uart_txd <= 0;
                if (baud_cnt >= BAUD_DIV - 1) begin
                    baud_cnt <= 0;
                    bit_cnt  <= 0;
                    state    <= TX_DATA_1;
                end else begin
                    baud_cnt <= baud_cnt + 1;
                end
            end
            
            TX_DATA_1: begin  // 发送8位数据
                uart_txd <= tx_data[bit_cnt];
                if (baud_cnt >= BAUD_DIV - 1) begin
                    baud_cnt <= 0;
                    if (bit_cnt >= 7) begin
                        state <= TX_STOP;
                    end else begin
                        bit_cnt <= bit_cnt + 1;
                    end
                end else begin
                    baud_cnt <= baud_cnt + 1;
                end
            end
            
            TX_STOP: begin  // 发送停止位
                uart_txd <= 1;
                if (baud_cnt >= BAUD_DIV - 1) begin
                    baud_cnt <= 0;
                    state    <= IDLE;
                end else begin
                    baud_cnt <= baud_cnt + 1;
                end
            end
            
            default: state <= IDLE;
        endcase
    end
end*/

always @(posedge clk_wr) begin
    if (reset) begin
        fifo_rd_en <= 'b0;
        //uart_tx_valid <= 'b0;
    end 
    else if(wr_cnt >= WRITE_CNT - 'd1) begin
        fifo_rd_en <= 'b1;
        //uart_tx_valid <= 'b1;
    end
    else if(fifo_empty) begin
        fifo_rd_en <= 'b0;
        //uart_tx_valid <= 'b0;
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
    
    .rdfull     (rdfull ),
    .rdusedw    (rdusedw),
    .wrempty    (wrempty),
    .wrusedw    (wrusedw)
);


endmodule