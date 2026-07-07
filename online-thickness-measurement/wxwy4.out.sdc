## Generated SDC file "wxwy4.out.sdc"

## Copyright (C) 1991-2013 Altera Corporation
## Your use of Altera Corporation's design tools, logic functions 
## and other software and tools, and its AMPP partner logic 
## functions, and any output files from any of the foregoing 
## (including device programming or simulation files), and any 
## associated documentation or information are expressly subject 
## to the terms and conditions of the Altera Program License 
## Subscription Agreement, Altera MegaCore Function License 
## Agreement, or other applicable license agreement, including, 
## without limitation, that your use is for the sole purpose of 
## programming logic devices manufactured by Altera and sold by 
## Altera or its authorized distributors.  Please refer to the 
## applicable agreement for further details.


## VENDOR  "Altera"
## PROGRAM "Quartus II"
## VERSION "Version 13.1.0 Build 162 10/23/2013 SJ Full Version"

## DATE    "Wed Dec 24 11:22:20 2025"

##
## DEVICE  "EP4CE6E22C8"
##


#**************************************************************
# Time Information
#**************************************************************

set_time_format -unit ns -decimal_places 3



#**************************************************************
# Create Clock
#**************************************************************

create_clock -name {altera_reserved_tck} -period 100.000 -waveform { 0.000 50.000 } [get_ports {altera_reserved_tck}]
create_clock -name {sys_clk} -period 20.000 -waveform { 0.000 10.000 } [get_ports {sys_clk}]


#**************************************************************
# Create Generated Clock
#**************************************************************

create_generated_clock -name {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]} -source [get_pins {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|inclk[0]}] -duty_cycle 50.000 -multiply_by 1 -master_clock {sys_clk} [get_pins {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]}] 
create_generated_clock -name {clock_inst|altpll_component|auto_generated|pll1|clk[0]} -source [get_pins {clock_inst|altpll_component|auto_generated|pll1|inclk[0]}] -duty_cycle 50.000 -multiply_by 5 -divide_by 2 -master_clock {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]} [get_pins {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] 
create_generated_clock -name {clock_inst|altpll_component|auto_generated|pll1|clk[1]} -source [get_pins {clock_inst|altpll_component|auto_generated|pll1|inclk[0]}] -duty_cycle 50.000 -multiply_by 3 -phase 45.000 -master_clock {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]} [get_pins {clock_inst|altpll_component|auto_generated|pll1|clk[1]}] 
create_generated_clock -name {clock_inst|altpll_component|auto_generated|pll1|clk[2]} -source [get_pins {clock_inst|altpll_component|auto_generated|pll1|inclk[0]}] -duty_cycle 50.000 -multiply_by 3 -master_clock {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]} [get_pins {clock_inst|altpll_component|auto_generated|pll1|clk[2]}] 


#**************************************************************
# Set Clock Latency
#**************************************************************



#**************************************************************
# Set Clock Uncertainty
#**************************************************************

set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[1]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -rise_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}] -fall_to [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]}] -rise_to [get_clocks {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]}] -fall_to [get_clocks {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]}] -rise_to [get_clocks {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]}] -fall_to [get_clocks {clock_and_reset|clk_wiz_0|altpll_component|auto_generated|pll1|clk[0]}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {altera_reserved_tck}] -rise_to [get_clocks {altera_reserved_tck}]  0.020  
set_clock_uncertainty -rise_from [get_clocks {altera_reserved_tck}] -fall_to [get_clocks {altera_reserved_tck}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {altera_reserved_tck}] -rise_to [get_clocks {altera_reserved_tck}]  0.020  
set_clock_uncertainty -fall_from [get_clocks {altera_reserved_tck}] -fall_to [get_clocks {altera_reserved_tck}]  0.020  


#**************************************************************
# Set Input Delay
#**************************************************************

set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[0]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[0]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[1]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[1]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[2]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[2]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[3]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[3]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[4]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[4]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[5]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[5]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[6]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[6]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[7]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[7]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[8]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[8]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[9]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[9]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[10]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[10]}]
set_input_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  3.000 [get_ports {adc_data[11]}]
set_input_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_data[11]}]


#**************************************************************
# Set Output Delay
#**************************************************************

set_output_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  2.000 [get_ports {adc_clk_p}]
set_output_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[2]}]  1.000 [get_ports {adc_clk_p}]
set_output_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  2.000 [get_ports {dac_clk}]
set_output_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  1.000 [get_ports {dac_clk}]
set_output_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  2.000 [get_ports {dac_data[0]}]
set_output_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  1.000 [get_ports {dac_data[0]}]
set_output_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  2.000 [get_ports {dac_data[1]}]
set_output_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  1.000 [get_ports {dac_data[1]}]
set_output_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  2.000 [get_ports {dac_data[2]}]
set_output_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  1.000 [get_ports {dac_data[2]}]
set_output_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  2.000 [get_ports {dac_data[3]}]
set_output_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  1.000 [get_ports {dac_data[3]}]
set_output_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  2.000 [get_ports {dac_data[4]}]
set_output_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  1.000 [get_ports {dac_data[4]}]
set_output_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  2.000 [get_ports {dac_data[5]}]
set_output_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  1.000 [get_ports {dac_data[5]}]
set_output_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  2.000 [get_ports {dac_data[6]}]
set_output_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  1.000 [get_ports {dac_data[6]}]
set_output_delay -add_delay -max -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  2.000 [get_ports {dac_data[7]}]
set_output_delay -add_delay -min -clock [get_clocks {clock_inst|altpll_component|auto_generated|pll1|clk[0]}]  1.000 [get_ports {dac_data[7]}]
set_output_delay -add_delay -max -clock [get_clocks {sys_clk}]  2.000 [get_ports {uart_txd}]
set_output_delay -add_delay -min -clock [get_clocks {sys_clk}]  1.000 [get_ports {uart_txd}]


#**************************************************************
# Set Clock Groups
#**************************************************************

set_clock_groups -asynchronous -group [get_clocks {altera_reserved_tck}] 
set_clock_groups -asynchronous -group [get_clocks {sys_clk}] -group [get_clocks {*clock_and_reset*pll1*}] -group [get_clocks {*clock_inst*pll1*}] 
set_clock_groups -asynchronous -group [get_clocks {altera_reserved_tck}] 
set_clock_groups -asynchronous -group [get_clocks {sys_clk}] -group [get_clocks {*clock_and_reset*pll1*}] -group [get_clocks {*clock_inst*pll1*}] 


#**************************************************************
# Set False Path
#**************************************************************

set_false_path -from [get_ports {uart_rxd}] 
set_false_path -to [get_ports {adc_oe}]
set_false_path -to [get_ports {adc_shdn}]
set_false_path -to [get_ports {dac_sleep}]
set_false_path -to [get_ports {ctrl}]


#**************************************************************
# Set Multicycle Path
#**************************************************************



#**************************************************************
# Set Maximum Delay
#**************************************************************



#**************************************************************
# Set Minimum Delay
#**************************************************************



#**************************************************************
# Set Input Transition
#**************************************************************

