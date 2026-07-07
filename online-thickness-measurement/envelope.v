module envelope
(
    input   	[11:0] 		data_in,      
    input         			clk,          
    input         			reset,        
    output 		[11:0] 		envelope_data  
);


reg [11:0] data_0; 
reg [11:0] data_1; 
reg [11:0] data_2; 
reg [11:0] data_3; 
reg [11:0] data_4; 


reg [11:0] envelope_reg;

assign envelope_data = envelope_reg;


always @(posedge clk) begin
    if (reset) begin
        data_0 <= 12'b0;
        data_1 <= 12'b0;
        data_2 <= 12'b0;
        data_3 <= 12'b0;
        data_4 <= 12'b0;
    end else begin
        data_0 <= data_in;
		data_1 <= data_0;
		data_2 <= data_1;
		data_3 <= data_2;
		data_4 <= data_3;
    end
end

always @(posedge clk) begin
    if (reset) begin
        envelope_reg <= 12'h810;
    end else begin
        if ((data_2 >= data_0) && (data_2 >= data_1) && 
            (data_2 >= data_3) && (data_2 >= data_4)) begin
            envelope_reg <= data_2; 
        end
    end
end

endmodule