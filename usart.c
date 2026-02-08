#include "usart.h"

// ===========================================
// USART初始化 (用于通过CH340发送数据到PC串口调试助手)
// ===========================================
void bsp_usart_init(void) {
    // 使能时钟
    rcu_periph_clock_enable(RCU_GPIOA);
    rcu_periph_clock_enable(RCU_USART0);
    
    // GPIO配置
    gpio_init(USART_GPIO_PORT, GPIO_MODE_AF_PP,      GPIO_OSPEED_50MHZ, USART_PIN_TX);  // TX - 复用推挽
    gpio_init(USART_GPIO_PORT, GPIO_MODE_IN_FLOATING, GPIO_OSPEED_50MHZ, USART_PIN_RX);  // RX - 浮空输入
    
    // USART配置
    usart_deinit(USART_INSTANCE);
    usart_baudrate_set(USART_INSTANCE, USART_BAUDRATE);
    usart_word_length_set(USART_INSTANCE, USART_WL_8BIT);
    usart_stop_bit_set(USART_INSTANCE, USART_STB_1BIT);
    usart_parity_config(USART_INSTANCE, USART_PM_NONE);
    usart_hardware_flow_rts_config(USART_INSTANCE, USART_RTS_DISABLE);
    usart_hardware_flow_cts_config(USART_INSTANCE, USART_CTS_DISABLE);
    usart_receive_config(USART_INSTANCE, USART_RECEIVE_ENABLE);
    usart_transmit_config(USART_INSTANCE, USART_TRANSMIT_ENABLE);
    usart_enable(USART_INSTANCE);
}

// ===========================================
// 发送单字节
// ===========================================
void usart_send_byte(uint8_t data) {
    usart_data_transmit(USART_INSTANCE, data);
    while (usart_flag_get(USART_INSTANCE, USART_FLAG_TBE) == RESET);
}

// ===========================================
// 发送字符串
// ===========================================
void usart_send_string(const char *str) {
    while (*str) {
        usart_send_byte(*str++);
    }
}

// ===========================================
// 发送一个字节的十六进制表示 (如 0x3A → "3A")
// ===========================================
static const char hex_table[] = "0123456789ABCDEF";

void usart_send_hex(uint8_t data) {
    usart_send_byte(hex_table[(data >> 4) & 0x0F]);
    usart_send_byte(hex_table[data & 0x0F]);
}

// ===========================================
// 发送缓冲区
// ===========================================
void usart_send_buffer(const uint8_t *buf, uint16_t len) {
    for (uint16_t i = 0; i < len; i++) {
        usart_send_byte(buf[i]);
    }
}

// ===========================================
// 重定向printf到USART (可选, 方便调试)
// ===========================================
int fputc(int ch, FILE *f) {
    usart_send_byte((uint8_t)ch);
    return ch;
}
