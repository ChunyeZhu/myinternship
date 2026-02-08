#include "spi.h"

// ===========================================
// SPI初始化 (STM32作为SPI主机)
// ===========================================
void bsp_spi_init(void) {
    // 使能时钟
    rcu_periph_clock_enable(RCU_GPIOA);
    rcu_periph_clock_enable(RCU_SPI0);
    rcu_periph_clock_enable(RCU_AF);
    
    gpio_pin_remap_config(GPIO_SPI0_REMAP, DISABLE);
    
    // GPIO配置
    gpio_init(SPI_GPIO_PORT, GPIO_MODE_AF_PP,       GPIO_OSPEED_50MHZ, SPI_PIN_SCK);   // SCK - 复用推挽
    gpio_init(SPI_GPIO_PORT, GPIO_MODE_IN_FLOATING,  GPIO_OSPEED_50MHZ, SPI_PIN_MISO);  // MISO - 浮空输入
    gpio_init(SPI_GPIO_PORT, GPIO_MODE_AF_PP,       GPIO_OSPEED_50MHZ, SPI_PIN_MOSI);  // MOSI - 复用推挽
    gpio_init(SPI_GPIO_PORT, GPIO_MODE_OUT_PP,      GPIO_OSPEED_50MHZ, SPI_PIN_CS);    // CS - 推挽输出(软件控制)
    
    // CS默认拉高(未选中)
    gpio_bit_set(SPI_GPIO_PORT, SPI_PIN_CS);
    
    // SPI参数配置
    spi_parameter_struct spi_init_struct;
    spi_init_struct.trans_mode           = SPI_TRANSMODE_FULLDUPLEX;    // 全双工
    spi_init_struct.device_mode          = SPI_MASTER;                  // 主机模式
    spi_init_struct.frame_size           = SPI_FRAMESIZE_8BIT;          // 8位帧
    spi_init_struct.clock_polarity_phase = SPI_CK_PL_LOW_PH_1EDGE;     // Mode 0: CPOL=0, CPHA=0
    spi_init_struct.nss                  = SPI_NSS_SOFT;                // 软件CS
    spi_init_struct.prescale             = SPI_PSC_64;                  // 分频64 (适配FPGA从机同步速度)
    spi_init_struct.endian               = SPI_ENDIAN_MSB;              // MSB先行
    
    spi_init(SPI_INSTANCE, &spi_init_struct);
    spi_enable(SPI_INSTANCE);
}

// ===========================================
// SPI 单字节收发 (全双工)
// ===========================================
uint8_t SPI_TransferByte(uint8_t data) {
    // 等待发送缓冲区空
    while (spi_i2s_flag_get(SPI_INSTANCE, SPI_FLAG_TBE) == RESET);
    spi_i2s_data_transmit(SPI_INSTANCE, data);
    
    // 等待接收缓冲区非空
    while (spi_i2s_flag_get(SPI_INSTANCE, SPI_FLAG_RBNE) == RESET);
    return (uint8_t)spi_i2s_data_receive(SPI_INSTANCE);
}

// ===========================================
// 从FPGA读取鼠标数据 (5字节SPI传输)
// ===========================================
// 时序:
//   CS↓ → 发0x01(命令),收dummy
//        → 发0xFF,收buttons
//        → 发0xFF,收dx
//        → 发0xFF,收dy
//        → 发0xFF,收wheel → CS↑
// ===========================================
void SPI_ReadMouseData(mouse_data_t *mouse) {
    // CS拉低,选中FPGA
    gpio_bit_reset(SPI_GPIO_PORT, SPI_PIN_CS);
    
    // 发送读命令 (从机此时返回0x00)
    SPI_TransferByte(SPI_CMD_READ_MOUSE);
    
    // 读取4字节鼠标数据
    mouse->buttons = SPI_TransferByte(0xFF);
    mouse->dx      = (int8_t)SPI_TransferByte(0xFF);
    mouse->dy      = (int8_t)SPI_TransferByte(0xFF);
    mouse->wheel   = (int8_t)SPI_TransferByte(0xFF);
    
    // CS拉高,结束传输
    gpio_bit_set(SPI_GPIO_PORT, SPI_PIN_CS);
}
