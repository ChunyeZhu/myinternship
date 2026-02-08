#ifndef __USART_H
#define __USART_H

#include "gd32f30x.h"
#include <stdio.h>

// ===========================================
// USART引脚定义 (连接CH340 USB转串口模块)
// ===========================================
// 使用USART0: PA9(TX), PA10(RX)
#define USART_INSTANCE      USART0
#define USART_GPIO_PORT     GPIOA
#define USART_PIN_TX        GPIO_PIN_9    // PA9 → CH340 RX
#define USART_PIN_RX        GPIO_PIN_10   // PA10 ← CH340 TX (本项目暂不用)
#define USART_BAUDRATE      115200

// ===========================================
// 函数声明
// ===========================================
void bsp_usart_init(void);
void usart_send_byte(uint8_t data);
void usart_send_string(const char *str);
void usart_send_hex(uint8_t data);
void usart_send_buffer(const uint8_t *buf, uint16_t len);

#endif
