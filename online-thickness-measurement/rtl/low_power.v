`timescale 1ns / 1ps
/*
*@author:Roxy
*@company:JNU
*@date:2025.5.28
*@function:低功耗模式
*/
module low_power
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
		
	output						adc_oe,
	output						adc_shdn,
	output						temp,
	output						ena_1,
	output                      ctrl,
	output			[11:0]		avoid_cnt,
	output						dac_sleep,
	output						func_en
);

reg						ena;
reg						temp_1;
reg 					ctrl_1;
reg		[11:0]			avoid_cnt_trans;

// 状态机状态定义 - 添加位宽声明
localparam [2:0] IDLE   = 3'd0;
localparam [2:0] HEADER = 3'd1;
localparam [2:0] DATA1  = 3'd2;
localparam [2:0] DATA2  = 3'd3;
localparam [2:0] DATA3  = 3'd4;
localparam [2:0] DATA4  = 3'd5;
localparam [2:0] FOOTER = 3'd6;

localparam [7:0]  HEADER_VALUE = 8'h0F; 
localparam [7:0]  FOOTER_VALUE = 8'hAA; 
localparam [11:0] AVOID   = 12'd400; 
localparam [11:0] AVOID_1 = 12'd850; 

reg 	[2:0] 				state; 

wire	[DATA_WIDTH-1:0]	uart_rx_data;
wire						uart_rx_en;

reg         frame_rx_en; 
reg [31:0]  data32; 
reg [31:0] 	data32_reg; 
reg [2:0] 	data_cnt;

always@(posedge clk)begin
    if(reset)begin
        state <= IDLE;
        data_cnt <= 3'd0;
        data32_reg <= 32'd0;
        frame_rx_en <= 1'b0;
    end
    else begin
        case(state)
            IDLE: begin
                frame_rx_en <= 1'b0; 
                data_cnt <= 3'd0; 
                if(uart_rx_en && uart_rx_data == HEADER_VALUE) begin
                    state <= HEADER;
                end
            end
            HEADER: begin
                data_cnt <= 3'd0;
                state <= DATA1;
            end
            DATA1: begin
                if(uart_rx_en) begin
                    data32_reg[7:0] <= uart_rx_data;
                    data_cnt <= data_cnt + 3'd1;
                    state <= DATA2;
                end
            end
            DATA2: begin
                if(uart_rx_en) begin
                    data32_reg[15:8] <= uart_rx_data;
                    data_cnt <= data_cnt + 3'd1;
                    state <= DATA3;
                end
            end
            DATA3: begin
                if(uart_rx_en) begin
                    data32_reg[23:16] <= uart_rx_data;
                    data_cnt <= data_cnt + 3'd1;
                    state <= DATA4;
                end
            end
            DATA4: begin
                if(uart_rx_en) begin
                    data32_reg[31:24] <= uart_rx_data;
                    data_cnt <= data_cnt + 3'd1;
                    state <= FOOTER;
                end
            end
            FOOTER: begin
                if(uart_rx_en && uart_rx_data == FOOTER_VALUE) begin
                    frame_rx_en <= 1'b1;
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
		ena				<=	1'b0;
		temp_1 			<=	1'b0;
		ctrl_1			<=	1'b0;
		avoid_cnt_trans	<=	AVOID;
	end
	else if (frame_rx_en) begin
		if (data32 == 32'd20)begin
			ena				<=	1'b1;
			temp_1			<=	1'b0;
			ctrl_1			<=	1'b0;
			avoid_cnt_trans	<=	AVOID;
		end	
		else if (data32 == 32'd10) begin
			ena				<=	1'b1;
			temp_1 			<=	1'b0;
			ctrl_1			<=	1'b1;
			avoid_cnt_trans	<=	AVOID_1;
		end
		else if(data32 == 32'd30) begin
			ena				<=	1'b1;
			temp_1 			<=	1'b1;
			ctrl_1			<=	1'b0;
			avoid_cnt_trans	<=	AVOID;
		end 
		else if (data32 == 32'd00) begin
			ena				<=	1'b0;
			temp_1 			<=	1'b0;
			ctrl_1			<=	1'b0;
			avoid_cnt_trans	<=	AVOID;
		end
		else if (data32 > 32'd100 && data32 < 32'd4096) begin
			avoid_cnt_trans <= data32[11:0];  // 显式取低12位
		end
		else begin  
			ena				<=	1'b0;
			temp_1 			<=	1'b0;
			ctrl_1			<=	1'b0;
			avoid_cnt_trans	<=	AVOID;
		end
	end
end

	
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

assign	func_en			= 	ena;
assign	adc_oe 			= 	ena ? 'd0 : 'd1;
assign	adc_shdn		= 	ena ? 'd0 : 'd1;
assign	dac_sleep 		= 	ena ? 'd0 : 'd1;
assign	temp 			= 	temp_1;
assign	ena_1 			=	ena;
assign  ctrl			=	ctrl_1;
assign  avoid_cnt		=	avoid_cnt_trans;

endmodule