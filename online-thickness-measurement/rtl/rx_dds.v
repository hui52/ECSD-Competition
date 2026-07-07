`timescale 1ns / 1ps
/*
*@author:Roxy
*@company:JNU
*@date:2025.1.24
*@function:串口接收指令控制
*/
 module rx_dds
 #(
	parameter 		CLK_FREQ = 50000000,		
	parameter 		BAUD_RATE = 115200,
	parameter		DATA_WIDTH = 8,
	parameter		STOP_WIDTH = 1,
	parameter		CHACK_TYPE = 0
 )(
	input							clk,
	input							reset,
	input							clk_125m,
	
	input							uart_rxd,
	input							dds_en,
	input							temp	, 
	input			[11:0]			avoid_cnt,
	output							dac_clk,
	output							done,
	output			[7:0]			dac_data
);
	
localparam [2:0]	WAVE_TYPE = 3'd0;		
localparam [31:0]	CNT_delay = 32'd5000000;      
localparam [31:0]	F_WORD = 32'd176798692; //d176798692,126798692
localparam [13:0]	P_WORD = 14'd4096;	  
localparam [3:0]	CYCLE = 4'd5;		
localparam 			ENA = 1'b1;	

reg		[2:0]			wave;		
reg		[31:0]			frequency;
reg		[3:0]			wave_cycle;
reg						wave_en;

wire	[DATA_WIDTH-1:0]	uart_rx_data;
wire						uart_rx_en;

/*uart_rx 
#(
	 .CLK_FREQ 		 	(CLK_FREQ 	),
    .BAUD_RATE       	(BAUD_RATE  ),
    .DATA_WIDTH      	(DATA_WIDTH ),
    .STOP_WIDTH      	(STOP_WIDTH ),
    .CHACK_TYPE      	(CHACK_TYPE )
)uart_rx_inst
(
	.clk					(clk),
    .reset					(reset),
						
    .uart_rxd				(uart_rxd),
						
    .uart_rx_en				(uart_rx_en),
    .uart_rx_data   		(uart_rx_data)
);*/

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
						
    .uart_rxd			(uart_rxd),
						
    .rx_data_valid		(uart_rx_en),      // 
    .rx_data   			(uart_rx_data),    // 
    .rx_parity_error	()                 // 
);

reg               	   	frame_rx_en; 
reg  [31:0]        	  	data32; 
reg  [11:0]       		threshold;  // 预留功能，暂未使用

always @(posedge clk) begin
   if (reset) begin
      frequency <= F_WORD;
      wave <= WAVE_TYPE;
      wave_en <= ENA;
      wave_cycle <= CYCLE;
   end
   else if (frame_rx_en) begin
		if (data32 <= 32'd10  &&  data32 > 32'd0) begin 
         wave_cycle <= data32[3:0];
		end 
		else if (data32 >= 32'd10 && data32 < 32'd1000) begin
			 threshold <= data32[11:0];  // 预留功能，暂未使用
		end 
		else if (data32 >= 32'd1000) begin
			frequency <= data32;
		end
	end
end

reg    [31:0]   		   frequency_1;
reg    [31:0]    		   frequency_2;
reg		[3:0]				cycle_2;
reg		[3:0]				cycle_1;

always @(posedge clk_125m) begin
    frequency_1 <= frequency;
    frequency_2 <= frequency_1;
    cycle_1 <= wave_cycle;
    cycle_2 <= cycle_1;
end

localparam [2:0] IDLE   = 3'd0;
localparam [2:0] HEADER = 3'd1;
localparam [2:0] DATA1  = 3'd2;
localparam [2:0] DATA2  = 3'd3;
localparam [2:0] DATA3  = 3'd4;
localparam [2:0] DATA4  = 3'd5;
localparam [2:0] FOOTER = 3'd6;

reg [2:0] state; 
reg [2:0] next_state; 

localparam [7:0] HEADER_VALUE = 8'h0A; 
localparam [7:0] FOOTER_VALUE = 8'hFF; 

reg [31:0] data32_reg; 
reg [2:0] data_cnt;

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

dds_ctrl
#(
    .CNT_delay       		(CNT_delay),
    .P_WORD 	     		(P_WORD)
)
dds_ctrl_inst
(
	.sys_clk     			(clk_125m),
	.sys_rst_n 		 		(reset),
	
	.wave					(wave), 
	.cycle					(cycle_2), 
	.ena					(wave_en), 
	.temp					(temp), 
	.avoid_cnt_1			(avoid_cnt	),
	.frequency				(frequency_2), 
		
	.dac_clk				(dac_clk),
	.done             		(done),
	.dac_data         		(dac_data)
);
                                                                                           
endmodule
