module wave_capture_system_2 (
    input  wire        clk_adc,      // 150MHz
    input  wire        clk_sys,      // 50Mhz
    input  wire        rst_n,        
    input  wire [11:0] adc_data,     
    input  wire        trigger_sig,  
    output wire        uart_tx,      
    output wire        tx_done       
);

    wire        fifo_wr_en;
    wire [7:0]  fifo_din; 
    wire        fifo_full;
    wire        fifo_wrempty; 
    
    wire [12:0] wrusedw; 

    wire        fifo_rd_en;
    wire [7:0]  fifo_dout;
    wire        fifo_empty;
    wire        fifo_rdfull;
    
    wire [12:0] rdusedw; 

    adc_capture_ctrl_2 u_capture_ctrl (
        .clk            (clk_adc),
        .rst_n          (rst_n),
        .adc_data       (adc_data),
        .trigger_sig    (trigger_sig), 
        .fifo_full      (fifo_full),
        .fifo_wrempty   (fifo_wrempty),
        .fifo_wr_en     (fifo_wr_en),
        .fifo_data_out  (fifo_din) 
    );


    dcfifo_8x800to8x800_2 dcfifo_inst (
        .aclr    (rst_n),
        .wrclk   (clk_adc),
        .wrreq   (fifo_wr_en & ~fifo_full),
        .data    (fifo_din),
        .wrfull  (fifo_full),
        .wrempty (fifo_wrempty),
        .wrusedw (wrusedw),
        
        .rdclk   (clk_sys),
        .rdreq   (fifo_rd_en & ~fifo_empty),
        .q       (fifo_dout),
        .rdempty (fifo_empty),
        .rdfull  (fifo_rdfull),
        .rdusedw (rdusedw)
    );

    // 串口发送模块 (逻辑无需修改，它会自动把 FIFO 发空)
    uart_tx_ctrl_2 #(
        .CLK_FREQ   (50_000_000), 
        .BAUD_RATE  (921600)      
    ) u_uart_ctrl (
        .clk        (clk_sys),
        .rst_n      (rst_n),

        .fifo_empty (fifo_empty),
        .fifo_dout  (fifo_dout),
        .fifo_rd_en (fifo_rd_en),

        .uart_tx    (uart_tx),
        .tx_done    (tx_done)     
    );

endmodule