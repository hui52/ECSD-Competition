module peak_new
#(
	parameter 						fthreshold = 'h960,
	parameter						fcount = 'd550,
	parameter						dcount = 'd2000
)
(
	input						         	clk,
	input						         	reset,
	input		[11:0]			      	data_in,	
	output		reg		[11:0]		interval

);

localparam		IDLE = 2'B00;
localparam		FTRIGGER = 2'B01;
localparam		DWAIT = 2'B10;
localparam		DTRIGGER = 2'B11;

reg		[11:0]		fcnt;
reg		[13:0]		dcnt;

reg		[11:0]		fcnt_max;
reg		[13:0]		dcnt_max;

reg		[1:0]		state;

reg		[11:0]		data_delay;
reg		[11:0]		fdata_max;
reg		[11:0]		ddata_max;

always@(posedge clk) begin
	data_delay <= data_in;
end

always@(posedge clk)begin
	if(reset)
		state <= IDLE;
	else if(data_in > fthreshold && state == IDLE)
		state <= FTRIGGER;
	else if(fcnt == fcount && state == FTRIGGER )
		state <= DTRIGGER;
	else if(ddata_max > fdata_max && state == DTRIGGER  )
		state <= IDLE;
	else if(dcnt == dcount && state == DTRIGGER  )
		state <= IDLE;
end

always@(posedge clk)begin
	if(reset)
		fcnt <= 'd0;
	else  if(state == FTRIGGER)
		fcnt <= fcnt + 'd1;
	else  if(state == IDLE)
		fcnt <= 'd0;
	else if(fcnt == fcount)
		fcnt <= fcnt;
	else
		fcnt <= fcnt;
end

always@(posedge clk)begin
	if(reset)
		dcnt <= 'd0;
	else  if(state == DTRIGGER)
		dcnt <= dcnt + 'd1;
	else  if(state == IDLE)
		dcnt <= 'd0;
	else if(dcnt == dcount)
		dcnt <= dcnt;
	else 
		dcnt <= dcnt;
end

always@(posedge clk)begin
	if(state == IDLE) begin
		fcnt_max <= 'd0;
		fdata_max <= data_in;
	end
	else  if(state == FTRIGGER)begin
		if(data_delay > fdata_max) begin
			fdata_max <= data_delay;
			fcnt_max <= fcnt;
		end
	end
		
end

always@(posedge clk)begin
	if(state == IDLE || state == FTRIGGER) begin
		dcnt_max <= 'd0;
		ddata_max <= data_in;
	end
	else  if(state == DTRIGGER)begin
		if(data_delay > ddata_max) begin
			ddata_max <= data_delay;
			dcnt_max <= dcnt;
		end
	end
		
end

always@(posedge clk)begin
	if(reset)
		interval <= 'd0;
	else  if(dcnt == dcount)
		interval <= dcnt_max + fcount - fcnt_max + 'd2;
	else 
		interval <= interval;
end



endmodule