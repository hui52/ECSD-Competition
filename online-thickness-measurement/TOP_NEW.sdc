#**************************************************************
# 时钟约束
#**************************************************************

# 系统时钟 50MHz
create_clock -name {sys_clk} -period 20.000 [get_ports {sys_clk}]

# 自动派生 PLL 时钟
derive_pll_clocks -create_base_clocks

# 时钟不确定性
derive_clock_uncertainty

#**************************************************************
# 异步时钟组
#**************************************************************

# JTAG 时钟与其他时钟异步
set_clock_groups -asynchronous -group [get_clocks {altera_reserved_tck}]

#**************************************************************
# DAC 输出接口 - False Path
#**************************************************************

# dac_clk 是 PLL 直接输出
set_false_path -to [get_ports {dac_clk}]

# dac_data 输出 - 与 dac_clk 同源，设为 false path
set_false_path -to [get_ports {dac_data[*]}]

#**************************************************************
# ADC 时钟输出 - False Path
#**************************************************************

set_false_path -to [get_ports {adc_clk_p}]

#**************************************************************
# 异步输入 - False Path
#**************************************************************

# UART 输入（根据实际端口名修改）
set_false_path -from [get_ports {uart_rxd}]

#**************************************************************
# 慢速控制输出 - False Path
#**************************************************************

set_false_path -to [get_ports {adc_oe}]
set_false_path -to [get_ports {adc_shdn}]
set_false_path -to [get_ports {dac_sleep}]
set_false_path -to [get_ports {ctrl}]
set_false_path -to [get_ports {uart_txd}]

#**************************************************************
# ADC 数据输入 - False Path（临时）
#**************************************************************

# 先设为 false path，确认时序后再改为正确约束
set_false_path -from [get_ports {adc_data[*]}]

#**************************************************************
# 跨时钟域 - False Path
#**************************************************************

# 使用通配符匹配所有可能的层次结构
set_false_path -from [get_registers {*frequency[*]}] -to [get_registers {*frequency_1[*]}]
set_false_path -from [get_registers {*wave_cycle[*]}] -to [get_registers {*cycle_1[*]}]