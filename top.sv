module top (
    input wire clk,           // 板载时钟 50MHz
    input wire rst_n,         // 复位按键
    
    // CH9350连接
    input wire ch9350_tx,     // CH9350的TX → FPGA的RX
    
    // SPI接口 (连接STM32主机)
    input wire spi_sck,       // SPI时钟
    input wire spi_mosi,      // 主出从入
    output wire spi_miso,     // 主入从出
    input wire spi_cs_n,      // 片选,低有效
    
    // 3颗LED (红/绿/蓝)
    output wire led_r,        // 红色LED
    output wire led_g,        // 绿色LED
    output wire led_b         // 蓝色LED
);

// ========== CH9350鼠标解码 ==========
wire left_btn, right_btn, mid_btn;
wire signed [8:0] mouse_dx, mouse_dy;
wire mouse_valid;
wire [7:0] hid_buttons, hid_dx, hid_dy, hid_wheel;

ch9350_mouse_decoder #(
    .CLK_FREQ(50_000_000),
    .BAUD_RATE(57600)
) u_ch9350 (
    .clk(clk),
    .rst_n(rst_n),
    .ch9350_rx(ch9350_tx),
    .left_button(left_btn),
    .right_button(right_btn),
    .middle_button(mid_btn),
    .mouse_dx(mouse_dx),
    .mouse_dy(mouse_dy),
    .mouse_data_valid(mouse_valid),
    .hid_buttons(hid_buttons),
    .hid_dx(hid_dx),
    .hid_dy(hid_dy),
    .hid_wheel(hid_wheel)
);

// ========== SPI Slave (FPGA→STM32) ==========
wire spi_data_read;

spi_slave u_spi (
    .clk(clk),
    .rst_n(rst_n),
    .spi_sck(spi_sck),
    .spi_mosi(spi_mosi),
    .spi_miso(spi_miso),
    .spi_cs_n(spi_cs_n),
    .mouse_buttons(hid_buttons),
    .mouse_dx(hid_dx),
    .mouse_dy(hid_dy),
    .mouse_wheel(hid_wheel),
    .mouse_data_valid(mouse_valid),
    .data_read_flag(spi_data_read)
);

// ==========================================================
// 3颗LED显示方案 (红R / 绿G / 蓝B)
// ==========================================================
// 编码策略:
//   红色LED(R): 鼠标按键状态
//     - 常亮   = 左键按下
//     - 快闪   = 右键按下
//     - 慢闪   = 中键按下
//   绿色LED(G): 有鼠标数据活动指示 (收到有效鼠标包时闪一下)
//   蓝色LED(B): SPI通信指示 (STM32读取数据时闪一下)
// ==========================================================

localparam CLK_FREQ = 50_000_000;

// ---------- 闪烁时钟分频 ----------
reg [24:0] blink_cnt;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        blink_cnt <= 0;
    else
        blink_cnt <= blink_cnt + 1;
end

wire fast_blink = blink_cnt[22];  // ~6Hz 快闪
wire slow_blink = blink_cnt[24];  // ~1.5Hz 慢闪

// ---------- 红色LED: 按键状态 ----------
reg led_r_reg;
always @(*) begin
    if (left_btn)
        led_r_reg = 1'b1;          // 左键: 常亮
    else if (right_btn)
        led_r_reg = fast_blink;    // 右键: 快闪
    else if (mid_btn)
        led_r_reg = slow_blink;    // 中键: 慢闪
    else
        led_r_reg = 1'b0;          // 无按键: 灭
end
assign led_r = led_r_reg;

// ---------- 绿色LED: 鼠标活动指示 ----------
// 收到有效鼠标数据时亮0.1秒
localparam GREEN_HOLD = CLK_FREQ / 10;  // 0.1秒
reg [22:0] green_cnt;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        green_cnt <= 0;
    end else begin
        if (mouse_valid)
            green_cnt <= GREEN_HOLD[22:0];
        else if (green_cnt > 0)
            green_cnt <= green_cnt - 1;
    end
end
assign led_g = (green_cnt > 0);

// ---------- 蓝色LED: SPI通信指示 ----------
// STM32读取数据时亮0.1秒
localparam BLUE_HOLD = CLK_FREQ / 10;
reg [22:0] blue_cnt;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        blue_cnt <= 0;
    end else begin
        if (spi_data_read)
            blue_cnt <= BLUE_HOLD[22:0];
        else if (blue_cnt > 0)
            blue_cnt <= blue_cnt - 1;
    end
end
assign led_b = (blue_cnt > 0);

endmodule
