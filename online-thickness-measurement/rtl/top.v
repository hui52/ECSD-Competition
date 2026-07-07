`timescale 1ns / 1ps




module top(
	input				    clk,
	input				   reset,
	input				   tx_ena,
	input	[11:0]		interval,
	
	output				uart_txd
    );

parameter         CLK_FREQ = 50000000;
parameter         BAUD_RATE = 115200;
parameter         DATA_WIDTH = 8;
parameter         STOP_WIDTH = 1;
parameter         CHACK_TYPE = 0;
	
wire								uart_tx_en;
wire		[DATA_WIDTH-1:0]		uart_tx_data;
wire								uart_tx_busy;

reg			[DATA_WIDTH-1:0]		wr_data;
reg									wr_en;

reg			[3:0]					cnt;



reg			[2:0]					state;
reg			[31:0]					delay;
always @(posedge clk) begin
	if(reset)begin
		state <= 'd0;
		wr_en <= 'd0;	
		delay <= 'd0;
	end
	else begin
		case(state)
		'd0: begin
			wr_en <= 'd0;	
			delay <= 'd0;
			if (tx_ena) begin//tx_ena_d0 && ~tx_ena_d1
				wr_en <= 1'b1;
				state <= 'd1;
			end
		end
		'd1: begin
			if (wr_en && cnt == 'd1) begin
				wr_en <= 1'b0;	
				state <= 'd2;
			end
		end
		'd2: begin
			if(delay == 'd10000000)begin
				state <= 'd0;
			end
			else begin
				delay <= delay + 'd1;
			end
		end
		endcase
	end
end


always@(posedge clk)begin
	if(reset)begin
		cnt <= 'd0;
	end
	else if(wr_en && cnt == 'd1)begin
		cnt <= 'd0;
	end
	else if(wr_en)begin
		cnt <= cnt + 1;
	end
end

always@(posedge clk)begin
	if(reset)begin
		wr_data <= 'd0;
	end
	else if(wr_en && (cnt % 2 == 0))begin
		wr_data <= {4'b0001,interval[11:8]};
	end
	else if(wr_en && (cnt % 2 == 1))begin
		wr_data <= interval[7:0];
	end
end

uart_tx #(
		.CLK_FREQ(CLK_FREQ),
		.BAUD_RATE(BAUD_RATE),
		.DATA_WIDTH(DATA_WIDTH),
		.STOP_WIDTH(STOP_WIDTH),
		.CHACK_TYPE(CHACK_TYPE)
	) uart_tx (
		.clk          (clk),
		.reset        (reset),

		.uart_txd     (uart_txd),

		.uart_tx_en   (uart_tx_en),
		.uart_tx_data (uart_tx_data),
		.uart_tx_busy (uart_tx_busy)
	);

uart_send uart_send
	(
		.clk          (clk),
		.reset        (reset),

		.wr_en        (wr_en),
		.wr_data      (wr_data),

		.uart_tx_en   (uart_tx_en),
		.uart_tx_data (uart_tx_data),
		.uart_tx_busy (uart_tx_busy)
	);

endmodule
