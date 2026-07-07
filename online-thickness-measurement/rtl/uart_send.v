`timescale 1ns / 1ps

module uart_send(
	input			 clk,
	input			 reset,

	input			 wr_en,    //外部模块写数据使能
	input	[7:0]	 wr_data,  //外部模块写数据

	output reg		 uart_tx_en,
	output reg [7:0] uart_tx_data,
	input 			 uart_tx_busy

    );

//FIFO端口信号
reg			wren;
reg	 [7:0]	din;
reg		    rd_en;
wire [7:0]	dout;
wire 	    full;
wire	    empty;
wire [7:0]	data_count;

reg		    fifo_error;

reg         uart_tx_busy_d0;
reg         uart_tx_busy_d1;

reg [1:0]   state;
localparam  IDLE = 2'b00;
localparam  SEND = 2'b01;
localparam  END  = 2'B10;

always @(posedge clk) begin
	wren <= wr_en;
	din  <= wr_data;
end

always @(posedge clk) begin
	uart_tx_busy_d0 <= uart_tx_busy;
	uart_tx_busy_d1 <= uart_tx_busy_d0;
end

always @(posedge clk) begin
	if (reset) begin
		state <= IDLE;
	end
	else begin
		case(state)
			IDLE : if (~empty) 
				   	  state <= SEND;
				   else 
				   	  state <= state;

			SEND : if (~uart_tx_busy_d0 && uart_tx_busy_d1) 
				      state <= END;
				   else 
				   	  state <= state;

			END  : state  <= IDLE;   	     		   	  
		endcase
	end
end

always @(posedge clk ) begin
	if (state == IDLE && ~empty) begin
		rd_en <= 1'b1;
	end
	else begin
		rd_en <= 1'b0;
	end
end

always @(posedge clk) begin
	if (rd_en) begin
		uart_tx_en 	  <= 1'b1;
		uart_tx_data  <= dout;
	end
	else begin
		uart_tx_en 	  <= 1'b0;
		uart_tx_data  <= uart_tx_data;
	end
end

always @(posedge clk) begin
	if (full && wren) 
		fifo_error <= 1'b1;
	else
		fifo_error <= fifo_error;
end


fifo_w8xd128  fifo_w8xd128(
  .clock(clk),             // input wire clk
  .data(din),   
  .sclr(reset),            // input wire [7 : 0] din
  .wrreq(wren),            // input wire wr_en
  .rdreq(rd_en),           // input wire rd_en
  .q(dout),                // output wire [7 : 0] dout
  .full(full),             // output wire full
  .empty(empty)            // output wire empty
);


endmodule
