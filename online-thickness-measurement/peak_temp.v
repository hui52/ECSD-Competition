module peak_temp
(
    input           		clk,
    input           		reset,
    input   		[11:0]  adc_data,
    input           		star,
    output reg 		[11:0]  peak_value,
    output          		new_peak 
);

reg [11:0]  adc_data_1;
reg [11:0]  adc_data_2;
reg [11:0]  value;
reg         new_peak_detected;
reg         star_prev; 

always @(posedge clk) begin
    if(reset) begin
        peak_value <= 0;
    end else if(star) begin
        peak_value <=	peak_value;
    end else begin
		peak_value	<=	value;
	end
end

assign new_peak = new_peak_detected;

always @(posedge clk) begin
    if(reset) begin
        adc_data_1 <= 0;
        adc_data_2 <= 0;
        star_prev <= 0;
    end else begin
        adc_data_1 <= adc_data;
        adc_data_2 <= adc_data_1;
        star_prev <= star;
    end
end

always @(posedge clk) begin
    if(reset) begin
        value <= 0;
        new_peak_detected <= 0;
    end else begin
        new_peak_detected <= 0; 
		
        if(star && !star_prev) begin
            value <= 0; 
        end
        if(star) begin
            if((adc_data_2 <= adc_data_1) && (adc_data_1 >= adc_data) && (adc_data_1 >= value)) begin
                value <= adc_data_1;
                new_peak_detected <= 1;
            end
        end
    end
end

endmodule