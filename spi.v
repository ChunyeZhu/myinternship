// ==========================================================
// SPI Slave 模块 (FPGA侧)
// ==========================================================
// 协议: STM32(主机) 通过SPI读取FPGA中的鼠标数据
// 模式: SPI Mode 0 (CPOL=0, CPHA=0), MSB first
// 传输: STM32发送1字节命令, FPGA返回4字节鼠标数据
//   命令 0x01 = 读鼠标数据
//   返回: [buttons, dx, dy, wheel] (4字节)
//
// 时序:
//   CS拉低 → 主机发8bit命令(同时从机发0x00)
//           → 主机发8bit dummy(从机发buttons)
//           → 主机发8bit dummy(从机发dx)
//           → 主机发8bit dummy(从机发dy)
//           → 主机发8bit dummy(从机发wheel)
//           → CS拉高
// ==========================================================

module spi_slave (
    input wire clk,              // 系统时钟 (50MHz)
    input wire rst_n,            // 复位,低有效
    
    // SPI接口 (连接STM32主机)
    input wire spi_sck,          // SPI时钟 (由STM32主机驱动)
    input wire spi_mosi,         // 主出从入
    output wire spi_miso,        // 主入从出
    input wire spi_cs_n,         // 片选,低有效
    
    // 鼠标数据输入 (来自ch9350解析模块)
    input wire [7:0] mouse_buttons,  // 按键状态
    input wire [7:0] mouse_dx,       // X位移
    input wire [7:0] mouse_dy,       // Y位移
    input wire [7:0] mouse_wheel,    // 滚轮
    input wire mouse_data_valid,     // 新数据有效脉冲
    
    // 状态输出
    output reg data_read_flag        // STM32已读取数据标志(脉冲)
);

// ========== SPI输入信号同步 (跨时钟域) ==========
reg sck_sync1, sck_sync2, sck_sync3;
reg mosi_sync1, mosi_sync2;
reg cs_sync1, cs_sync2;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        sck_sync1  <= 0; sck_sync2  <= 0; sck_sync3 <= 0;
        mosi_sync1 <= 0; mosi_sync2 <= 0;
        cs_sync1   <= 1; cs_sync2   <= 1;
    end else begin
        sck_sync1  <= spi_sck;    sck_sync2  <= sck_sync1;  sck_sync3 <= sck_sync2;
        mosi_sync1 <= spi_mosi;   mosi_sync2 <= mosi_sync1;
        cs_sync1   <= spi_cs_n;   cs_sync2   <= cs_sync1;
    end
end

// SCK边沿检测
wire sck_rising  = sck_sync2 && !sck_sync3;
wire sck_falling = !sck_sync2 && sck_sync3;
wire cs_active   = !cs_sync2;

// ========== 数据锁存缓冲 ==========
// 当有新的鼠标数据到来时锁存, 保证SPI传输期间数据不变
reg [7:0] buf_buttons;
reg [7:0] buf_dx;
reg [7:0] buf_dy;
reg [7:0] buf_wheel;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        buf_buttons <= 0;
        buf_dx      <= 0;
        buf_dy      <= 0;
        buf_wheel   <= 0;
    end else if (mouse_data_valid && !cs_active) begin
        // 只在CS未选中时更新缓冲,防止传输中途数据变化
        buf_buttons <= mouse_buttons;
        buf_dx      <= mouse_dx;
        buf_dy      <= mouse_dy;
        buf_wheel   <= mouse_wheel;
    end
end

// ========== SPI从机收发逻辑 ==========
reg [2:0] bit_cnt;           // 当前字节内bit计数 (0~7)
reg [2:0] byte_cnt;          // 当前传输的字节序号 (0=cmd, 1~4=data)
reg [7:0] rx_shift;          // 接收移位寄存器
reg [7:0] tx_shift;          // 发送移位寄存器
reg [7:0] cmd_reg;           // 接收到的命令

// MISO输出: 移位寄存器最高位
assign spi_miso = cs_active ? tx_shift[7] : 1'bz;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        bit_cnt    <= 0;
        byte_cnt   <= 0;
        rx_shift   <= 0;
        tx_shift   <= 8'h00;
        cmd_reg    <= 0;
        data_read_flag <= 0;
    end else begin
        data_read_flag <= 0;
        
        if (!cs_active) begin
            // CS未选中,复位状态
            bit_cnt  <= 0;
            byte_cnt <= 0;
            tx_shift <= 8'h00;  // 第一个字节从机发送0x00
            cmd_reg  <= 0;
        end else begin
            // ---- SCK上升沿: 采样MOSI (接收) ----
            if (sck_rising) begin
                rx_shift <= {rx_shift[6:0], mosi_sync2};
                bit_cnt  <= bit_cnt + 1;
                
                if (bit_cnt == 7) begin
                    // 一个字节接收完成
                    if (byte_cnt == 0) begin
                        // 第0字节是命令
                        cmd_reg <= {rx_shift[6:0], mosi_sync2};
                    end
                    
                    byte_cnt <= byte_cnt + 1;
                    
                    // 准备下一个字节要发送的数据
                    case (byte_cnt)
                        3'd0: tx_shift <= buf_buttons;  // 命令字节接收完,准备发buttons
                        3'd1: tx_shift <= buf_dx;       // buttons发完,准备发dx
                        3'd2: tx_shift <= buf_dy;       // dx发完,准备发dy
                        3'd3: begin
                            tx_shift <= buf_wheel;      // dy发完,准备发wheel
                            data_read_flag <= 1;        // 标记数据已被读取
                        end
                        default: tx_shift <= 8'h00;
                    endcase
                end
            end
            
            // ---- SCK下降沿: 移位MISO (发送) ----
            if (sck_falling && bit_cnt != 0) begin
                tx_shift <= {tx_shift[6:0], 1'b0};
            end
        end
    end
end

endmodule
