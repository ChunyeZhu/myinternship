#ifndef __SPI_H
#define __SPI_H

#include "gd32f30x.h"
#include <stdio.h>

// ===========================================
// SPI引脚定义 (连接FPGA SPI Slave)
// ===========================================
#define SPI_GPIO_PORT       GPIOA
#define SPI_PIN_SCK         GPIO_PIN_5   // PA5 - SPI0_SCK
#define SPI_PIN_MISO        GPIO_PIN_6   // PA6 - SPI0_MISO
#define SPI_PIN_MOSI        GPIO_PIN_7   // PA7 - SPI0_MOSI
#define SPI_PIN_CS          GPIO_PIN_4   // PA4 - 软件CS (手动控制)
#define SPI_INSTANCE        SPI0

// SPI命令定义 (与FPGA SPI Slave协议匹配)
#define SPI_CMD_READ_MOUSE  0x01         // 读取鼠标数据命令

// ===========================================
// 鼠标数据结构
// ===========================================
typedef struct {
    uint8_t buttons;     // bit0=左键, bit1=右键, bit2=中键
    int8_t  dx;          // X位移 (有符号)
    int8_t  dy;          // Y位移 (有符号)
    int8_t  wheel;       // 滚轮 (有符号)
} mouse_data_t;

// ===========================================
// 函数声明
// ===========================================
void bsp_spi_init(void);
uint8_t SPI_TransferByte(uint8_t data);
void SPI_ReadMouseData(mouse_data_t *mouse);

#endif

