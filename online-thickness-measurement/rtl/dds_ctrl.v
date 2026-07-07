`timescale 1ns/1ps

module  dds_ctrl
#(	
	parameter [31:0] CNT_delay = 32'd5000000,      
	parameter [13:0] P_WORD = 14'd4096	  
)
(
input   	wire            		sys_clk     	,
input  		wire            		sys_rst_n  	 	,
input		wire		[2:0]		wave			,
input		wire		[3:0]		cycle			,
input		wire					ena				,
input		wire		[31:0]		frequency		,	
input								temp			, 
input			        [11:0]		avoid_cnt_1		,
output		wire					dac_clk			,
output                  			done			,
output  	wire    	[7:0]   	dac_data        ,
output      reg    		[11:0]   	avoid_cnt		
//output                  [2:0]       flag_1          ,   
//output      			[31:0]		cnt_1				       
);

assign		dac_clk = ~sys_clk						;
			
localparam [2:0]	delay 	=	3'b001				;
localparam [2:0]	start 	=	3'b010				;
localparam [2:0]	idle  	=	3'b000				;
			
reg     	[31:0]  	fre_add 					;
reg     	[7:0]  		rom_addr_reg 				;
reg     	[7:0]  		rom_addr					;
reg			[31:0]		cnt							;

reg			[2:0]		flag						;
wire		[15:0]  	data						;
wire		[15:0]  	data_2						;
reg     	[11:0]  	rom_addr_temp				;
reg			[7:0]		T_num						;
				
//assign     flag_1 = flag;            
//assign      cnt_1 = cnt;  
    
reg				balance								;
reg				balance_1							;
reg				balance_2							;

reg             		avoid						;
//reg    		[11:0]   	avoid_cnt				;    
assign  				done = avoid				;
 
reg 		[7:0] 		final_data					;

always @(*) begin
    if (temp == 1'b0) begin
			final_data = data[7:0];
		end 
		else if (temp == 1'b1) begin
            final_data = data_2[7:0];
        end 
		else begin
            final_data = data[7:0];
        end
end

always@(posedge sys_clk)begin
	balance_1 <= balance;
	balance_2 <= balance_1;
end

assign dac_data = (wave == 3'd0 || wave == 3'd4) ? (balance_2 || balance_1) ? 8'h7f : final_data : final_data;

always@(posedge sys_clk)begin
    if(sys_rst_n)begin
		flag  <=  idle;
		T_num <= 8'd1;
		avoid <= 1'b0;
		fre_add <= 32'd0;
		rom_addr_reg <= 8'd0;
		rom_addr <= 8'd0;
		rom_addr_temp <= 12'd0;
		cnt <= 32'd0;           
		//balance <= 1'b0;
		avoid_cnt <= 12'd0;     
		//balance_1 <= 1'b0;
		//balance_2 <= 1'b0;
	end
	else
	begin
		case(flag)
			idle:
			begin
				fre_add <=  32'd0						;
				rom_addr_reg   <=  8'd0					;
				cnt <= 32'd0							;
				rom_addr <= 8'd0						;
				flag <= start							;
				balance <= 1'b0							;
				avoid <= 1'b0							;
				avoid_cnt <= 12'd0						;
			end	
			start:
			begin	
			if(1) begin
					avoid <= 1'b1						;
					avoid_cnt <= avoid_cnt + 12'd1		;
					fre_add <=  fre_add + frequency		;
					rom_addr_reg    <=  fre_add[31:24] 	; 
					rom_addr    <=  rom_addr_reg		;
					rom_addr_temp <= rom_addr			;
					if(rom_addr < rom_addr_temp)begin
						T_num <= T_num + 8'd1			;
					end
					else if(T_num == cycle + 4'd1)begin
						balance <= 1'b1					;
						T_num <= 8'd0					;
						rom_addr <= rom_addr			;
						flag <= delay					;
					end
				end
				else
					flag <= idle						;
			end
			delay:
			begin
			    avoid_cnt <= avoid_cnt + 12'd1			;
			    if(avoid_cnt == avoid_cnt_1)begin
			         avoid_cnt <= 12'd0					;
			         avoid <= 1'b0						;
			    end
				if(cnt == CNT_delay)begin
					cnt <= 32'd0						;
					flag <= idle						;
				end
				else
					cnt <= cnt + 32'd1					;
			end
			default: flag <= idle						;
		endcase
	end
end


blk_mem_gen_0  blk_mem_gen_0_inst
	(
		.address 	(rom_addr)							,
		.clock 		(sys_clk)							,
		.q		 	(data)
	);


blk_mem_gen_1  blk_mem_gen_1_inst
	(
		.address 	(rom_addr)							,
		.clock 		(sys_clk)							,
		.q		 	(data_2)
	);

endmodule