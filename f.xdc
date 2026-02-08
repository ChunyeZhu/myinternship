# ===========================================
# 时钟约束 (请根据实际FPGA板卡修改引脚号XX)
# ===========================================
set_property PACKAGE_PIN XX [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -period 20.000 -name sys_clk [get_ports clk]

# ===========================================
# 复位按键
# ===========================================
set_property PACKAGE_PIN XX [get_ports rst_n]
set_property IOSTANDARD LVCMOS33 [get_ports rst_n]

# ===========================================
# CH9350接口 (CH9350 TX → FPGA RX)
# ===========================================
set_property PACKAGE_PIN XX [get_ports ch9350_tx]
set_property IOSTANDARD LVCMOS33 [get_ports ch9350_tx]

# ===========================================
# SPI接口 (FPGA Slave ↔ STM32 Master)
# ===========================================
set_property PACKAGE_PIN XX [get_ports spi_sck]
set_property IOSTANDARD LVCMOS33 [get_ports spi_sck]

set_property PACKAGE_PIN XX [get_ports spi_mosi]
set_property IOSTANDARD LVCMOS33 [get_ports spi_mosi]

set_property PACKAGE_PIN XX [get_ports spi_miso]
set_property IOSTANDARD LVCMOS33 [get_ports spi_miso]

set_property PACKAGE_PIN XX [get_ports spi_cs_n]
set_property IOSTANDARD LVCMOS33 [get_ports spi_cs_n]

# ===========================================
# 3颗LED (红/绿/蓝)
# ===========================================
set_property PACKAGE_PIN XX [get_ports led_r]
set_property IOSTANDARD LVCMOS33 [get_ports led_r]

set_property PACKAGE_PIN XX [get_ports led_g]
set_property IOSTANDARD LVCMOS33 [get_ports led_g]

set_property PACKAGE_PIN XX [get_ports led_b]
set_property IOSTANDARD LVCMOS33 [get_ports led_b]
