`timescale 1ns / 1ps

module clock_and_reset(
	input  wire		clkin_50m,
	output wire     clkout_50M,
	output reg		reset
    );

wire locked;
wire clkout;
reg [11:0] cnt;

always @(posedge clkout or negedge locked) begin
	if (~locked) begin
		cnt   <= 12'd0;
		reset <= 1'b1;
	end
	else if (cnt <= 12'd500) begin
		cnt   <= cnt + 1'b1;
		reset <= 1'b1;
	end
	else begin
		cnt   <= cnt;
		reset <= 1'b0;
	end
end

assign clkout_50M = clkout;

  clk_wiz_0 clk_wiz_0
   (
    // Clock out ports
    .c0(clkout),     // output clk_out1
    // Status and control signals
    .areset(1'b0), // input reset
    .locked(locked),       // output locked
   // Clock in ports
    .inclk0(clkin_50m)
    ); 



endmodule
