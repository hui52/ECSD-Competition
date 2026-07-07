`timescale 1ns / 1ps
/*
*@author:L_Monster
*@company:JNU
*@date:2025.10.21
*@function:数据交互
*/
module interactive
#(
	parameter 		CLK_FREQ = 50000000,		
	parameter 		BAUD_RATE = 115200,
	parameter		DATA_WIDTH = 8,
	parameter		STOP_WIDTH = 1,
	parameter		CHACK_TYPE = 0
)
(
	input						clk,
	input						reset,
	
	input						uart_rx,
		
	output						ctrl,
	output						temp,
	output			[11:0]		avoid_cnt
);

reg						temp_trans;
reg 					ctrl_1;
reg		[11:0]			avoid_cnt_trans;

localparam IDLE = 0;
localparam HEADER = 1;
localparam DATA1 = 2;
localparam DATA2 = 3;
localparam DATA3 = 4;
localparam DATA4 = 5;
localparam FOOTER = 6;
localparam HEADER_VALUE = 8'hA0; 
localparam FOOTER_VALUE = 8'hF0; 
localparam AVOID = 12'd400; 
localparam AVOID_1 = 12'd850; 



reg [2:0] 	state; 
reg [2:0] 	next_state; 

wire	[DATA_WIDTH-1:0]	uart_rx_data;
wire							uart_rx_en;

reg         frame_rx_en; 
reg [31:0]  data32; 
reg [11:0]  threshold;

reg [31:0] 	data32_reg; 
reg [2:0] 	data_cnt;

always@(posedge clk)begin
    if(reset)begin
        state <= IDLE;
        data_cnt <= 'd0;
        data32_reg <= 'd0;
        frame_rx_en <= 'd0;
    end
    else begin
        case(state)
            IDLE: begin
                frame_rx_en <= 'd0; 
                data_cnt <= 'd0; 
                if(uart_rx_en && uart_rx_data == HEADER_VALUE) begin
                    state <= HEADER;
                end
            end
            HEADER: begin
                data_cnt <= 'd0;
                state <= DATA1;
            end
            DATA1: begin
                if(uart_rx_en) begin
                    data32_reg[7:0] <= uart_rx_data;
                    data_cnt <= data_cnt + 1;
                    state <= DATA2;
                end
            end
            DATA2: begin
                if(uart_rx_en) begin
                    data32_reg[15:8] <= uart_rx_data;
                    data_cnt <= data_cnt + 1;
                    state <= DATA3;
                end
            end
            DATA3: begin
                if(uart_rx_en) begin
                    data32_reg[23:16] <= uart_rx_data;
                    data_cnt <= data_cnt + 1;
                    state <= DATA4;
                end
            end
            DATA4: begin
                if(uart_rx_en) begin
                    data32_reg[31:24] <= uart_rx_data;
                    data_cnt <= data_cnt + 1;
                    state <= FOOTER;
                end
            end
            FOOTER: begin
                if(uart_rx_en && uart_rx_data == FOOTER_VALUE) begin
                    frame_rx_en <= 'd1;
                    data32 <= data32_reg;
                    state <= IDLE;
                end else if (uart_rx_en) begin
                    state <= IDLE;
                end
            end
            default: begin
                state <= IDLE;
            end
        endcase
    end
end

always @(posedge clk) begin
   if (reset) begin
        temp_trans          <= 'd0;
        avoid_cnt_trans     <= AVOID;
        ctrl_1    <= 'd0;
   end
   else if (frame_rx_en) begin
        if (data32 == 32'd10) begin
        temp_trans          <= 'd0;
        avoid_cnt_trans     <= AVOID_1;
        ctrl_1    <= 'd1;
        end
        else if (data32 == 32'd0) begin
        temp_trans          <= 'd1;
        ctrl_1    <= 'd0;
        end
        else if (data32 > 32'd10 && data32 < 32'd4096) begin
            avoid_cnt_trans <= data32;
        end
        else begin
			temp_trans          <= 'd0;
			avoid_cnt_trans     <= AVOID;
			ctrl_1    <= 'd0;
        end
    end
end
	
	assign  ctrl		=	ctrl_1;
	assign	temp 		= 	temp_trans;
	assign	avoid_cnt	= 	avoid_cnt_trans;
	
uart_rx 
#(
	 .CLK_FREQ 		 	(CLK_FREQ 	),
    .BAUD_RATE       	(BAUD_RATE  ),
    .DATA_WIDTH      	(DATA_WIDTH ),
    .STOP_WIDTH      	(STOP_WIDTH ),
    .CHACK_TYPE      	(CHACK_TYPE )
)uart_rx_inst
(
			.clk				(clk),
			.reset				(reset),
						
			.uart_rxd			(uart_rx),
						
			.uart_rx_en			(uart_rx_en),
			.uart_rx_data   	(uart_rx_data)
);


endmodule