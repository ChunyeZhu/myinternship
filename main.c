// ===========================================
// main.c - STM32 (GD32F30x) 主程序
// ===========================================
// 功能:
//   1. SPI主机轮询读取FPGA中的鼠标数据 (4字节HID)
//   2. 通过USART → CH340 → PC串口调试助手 显示鼠标数据
//
// 数据流:
//   鼠标 → CH9350 → FPGA(解析) → SPI → STM32 → USART → CH340 → PC
// ===========================================

#include "gd32f30x.h"
#include "systick.h"
#include "spi.h"
#include "usart.h"

// ===========================================
// 轮询间隔 (ms)
// ===========================================
#define POLL_INTERVAL_MS    10   // 10ms轮询一次 (100Hz, 匹配鼠标报告率)

// ===========================================
// 格式化发送鼠标数据到串口调试助手
// ===========================================
// 方式1: HEX格式 (方便调试)
//   输出: "M: BTN=07 DX=FE DY=03 WL=00\r\n"
//
// 方式2: 二进制协议 (方便上位机解析)
//   帧头 0xAA 0x55 + buttons + dx + dy + wheel + checksum
// ===========================================

static void send_mouse_hex(const mouse_data_t *m) {
    usart_send_string("M: BTN=");
    usart_send_hex(m->buttons);
    usart_send_string(" DX=");
    usart_send_hex((uint8_t)m->dx);
    usart_send_string(" DY=");
    usart_send_hex((uint8_t)m->dy);
    usart_send_string(" WL=");
    usart_send_hex((uint8_t)m->wheel);
    
    // 附加可读信息
    if (m->buttons & 0x01) usart_send_string(" [L]");
    if (m->buttons & 0x02) usart_send_string(" [R]");
    if (m->buttons & 0x04) usart_send_string(" [M]");
    
    usart_send_string("\r\n");
}

static void send_mouse_binary(const mouse_data_t *m) {
    uint8_t frame[7];
    frame[0] = 0xAA;                   // 帧头1
    frame[1] = 0x55;                   // 帧头2
    frame[2] = m->buttons;             // 按键
    frame[3] = (uint8_t)m->dx;         // X位移
    frame[4] = (uint8_t)m->dy;         // Y位移
    frame[5] = (uint8_t)m->wheel;      // 滚轮
    frame[6] = frame[2] ^ frame[3] ^ frame[4] ^ frame[5]; // XOR校验
    
    usart_send_buffer(frame, 7);
}

// ===========================================
// 主函数
// ===========================================
int main(void) {
    // 系统时钟配置 (使用默认或HSE)
    SystemInit();
    systick_config();
    
    // 外设初始化
    bsp_usart_init();
    bsp_spi_init();
    
    // 启动提示
    usart_send_string("\r\n=== Mouse SPI Reader Started ===\r\n");
    usart_send_string("Polling FPGA for mouse data...\r\n\r\n");
    
    mouse_data_t mouse;
    mouse_data_t prev_mouse = {0, 0, 0, 0};
    
    while (1) {
        // 通过SPI从FPGA读取鼠标数据
        SPI_ReadMouseData(&mouse);
        
        // 只在数据有变化时发送 (减少串口刷屏)
        if (mouse.buttons != prev_mouse.buttons ||
            mouse.dx != 0 || mouse.dy != 0 || mouse.wheel != 0) {
            
            // 方式1: HEX可读格式 (打开串口调试助手直接看)
            send_mouse_hex(&mouse);
            
            // 方式2: 二进制协议 (如果上位机需要解析,取消注释下面这行)
            // send_mouse_binary(&mouse);
        }
        
        prev_mouse = mouse;
        
        // 等待轮询间隔
        delay_1ms(POLL_INTERVAL_MS);
    }
}
