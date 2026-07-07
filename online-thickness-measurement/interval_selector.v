module interval_selector
(
    input                       clk,
    input                       reset,
    input                       intervals_valid,
    input       [11:0]          interval_1,
    input       [11:0]          interval_2,
    input       [11:0]          interval_3,
    output reg  [11:0]          selected_interval,  
    output reg                  selection_valid     
);

    localparam DEVIATION_THRESHOLD = 12'd10;

    reg [11:0] int1_reg;
    reg [11:0] int2_reg;
    reg [11:0] int3_reg;
    reg valid_reg;
    
    wire [11:0] diff12; 
    wire [11:0] diff23;
    wire [11:0] diff13; 
    
    wire sim_12;
    wire sim_23;
    wire sim_13;

    always @(posedge clk) begin
        if (reset) begin
            int1_reg <= 0;
            int2_reg <= 0;
            int3_reg <= 0;
            valid_reg <= 0;
        end else begin
            int1_reg <= interval_1;
            int2_reg <= interval_2;
            int3_reg <= interval_3;
            valid_reg <= intervals_valid;
        end
    end


    assign diff12 = (int1_reg >= int2_reg) ? (int1_reg - int2_reg) : (int2_reg - int1_reg);
    assign diff23 = (int2_reg >= int3_reg) ? (int2_reg - int3_reg) : (int3_reg - int2_reg);
    assign diff13 = (int1_reg >= int3_reg) ? (int1_reg - int3_reg) : (int3_reg - int1_reg);

    assign sim_12 = (diff12 <= DEVIATION_THRESHOLD);
    assign sim_23 = (diff23 <= DEVIATION_THRESHOLD);
    assign sim_13 = (diff13 <= DEVIATION_THRESHOLD);

    always @(posedge clk) begin
        if (reset) begin
            selected_interval <= 0;
            selection_valid <= 0;
        end else if (valid_reg) begin
            selection_valid <= 1;
            
            if ((int3_reg != 0) && !sim_12 && !sim_13 && sim_23) begin
                selected_interval <= int2_reg;
            end 
            else begin
                selected_interval <= int1_reg;
            end
        end else begin
            selection_valid <= 0;
        end
    end

endmodule