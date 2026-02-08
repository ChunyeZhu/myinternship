module ch9350_mouse_decoder #(
    parameter CLK_FREQ = 50_000_000,    // 系统时钟频率,默认50MHz
    parameter BAUD_RATE = 57600          // CH9350波特率
)(
    input wire clk,              // 系统时钟
    input wire rst_n,            // 复位信号,低电平有效
    
    // CH9350 UART接口
    input wire ch9350_rx,        // 从CH9350接收数据(连接CH9350的TX)
    
    // 鼠标按键状态输出
    output reg left_button,
    output reg right_button,
    output reg middle_button,
    
    // 鼠标移动输出 (有符号)
    output reg signed [8:0] mouse_dx,
    output reg signed [8:0] mouse_dy,
    output reg mouse_data_valid,          // 鼠标数据有效脉冲
    
    // HID原始字节输出 (供SPI传输)
    output reg [7:0] hid_buttons,         // HID字节0: 按键
    output reg [7:0] hid_dx,              // HID字节1: X位移
    output reg [7:0] hid_dy,              // HID字节2: Y位移
    output reg [7:0] hid_wheel            // HID字节3: 滚轮
);

// ========== UART接收模块实例化 ==========
wire [7:0] rx_data;
wire rx_data_ready;

uart_receiver #(
    .CLK_FREQ(CLK_FREQ),
    .BAUD_RATE(BAUD_RATE)
) uart_rx_inst (
    .clk(clk),
    .rst_n(rst_n),
    .rx_in(ch9350_rx),
    .rx_data(rx_data),
    .rx_data_ready(rx_data_ready)
);

// ==========================================================
// CH9350 鼠标数据帧格式解析
// ==========================================================
// CH9350 串口输出数据帧格式:
//   字节0: 0x57       (帧头1)
//   字节1: 0xAB       (帧头2)
//   字节2: 0x05       (命令字: 表示USB设备数据)
//   字节3: 0x04       (数据长度: 4字节HID鼠标数据)
//   字节4: buttons    (HID鼠标字节0: bit0=左键, bit1=右键, bit2=中键)
//   字节5: dx         (HID鼠标字节1: X位移, 有符号)
//   字节6: dy         (HID鼠标字节2: Y位移, 有符号)
//   字节7: wheel      (HID鼠标字节3: 滚轮)
// ==========================================================

// 帧解析状态机
typedef enum logic [3:0] {
    S_IDLE,             // 等待帧头1
    S_HEAD2,            // 等待帧头2
    S_CMD,              // 等待命令字
    S_LEN,              // 等待数据长度
    S_DATA,             // 接收HID数据
    S_SKIP              // 跳过非鼠标数据
} parse_state_t;

parse_state_t parse_state;

reg [7:0] frame_cmd;            // 命令字
reg [7:0] frame_len;            // 数据长度
reg [3:0] data_cnt;             // 已接收数据计数
reg [7:0] hid_data [0:3];       // HID鼠标原始数据(最多4字节)
reg [7:0] skip_cnt;             // 需要跳过的字节数

// 超时计数器: 如果帧接收中间超时,则回到IDLE
reg [19:0] timeout_cnt;
localparam TIMEOUT_VAL = CLK_FREQ / 100; // 10ms超时

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        parse_state     <= S_IDLE;
        frame_cmd       <= 0;
        frame_len       <= 0;
        data_cnt        <= 0;
        skip_cnt        <= 0;
        timeout_cnt     <= 0;
        left_button     <= 0;
        right_button    <= 0;
        middle_button   <= 0;
        mouse_dx        <= 0;
        mouse_dy        <= 0;
        mouse_data_valid <= 0;
        hid_buttons     <= 0;
        hid_dx          <= 0;
        hid_dy          <= 0;
        hid_wheel       <= 0;
        hid_data[0]     <= 0;
        hid_data[1]     <= 0;
        hid_data[2]     <= 0;
        hid_data[3]     <= 0;
    end else begin
        mouse_data_valid <= 0;
        
        // 超时处理: 帧解析中途超时回IDLE
        if (parse_state != S_IDLE) begin
            if (timeout_cnt >= TIMEOUT_VAL) begin
                parse_state <= S_IDLE;
                timeout_cnt <= 0;
            end else begin
                timeout_cnt <= timeout_cnt + 1;
            end
        end
        
        if (rx_data_ready) begin
            timeout_cnt <= 0;  // 收到数据重置超时
            
            case (parse_state)
                // ------- 等待帧头1: 0x57 -------
                S_IDLE: begin
                    if (rx_data == 8'h57) begin
                        parse_state <= S_HEAD2;
                    end
                end
                
                // ------- 等待帧头2: 0xAB -------
                S_HEAD2: begin
                    if (rx_data == 8'hAB) begin
                        parse_state <= S_CMD;
                    end else begin
                        parse_state <= S_IDLE;  // 帧头不匹配,重新同步
                    end
                end
                
                // ------- 接收命令字 -------
                S_CMD: begin
                    frame_cmd   <= rx_data;
                    parse_state <= S_LEN;
                end
                
                // ------- 接收数据长度 -------
                S_LEN: begin
                    frame_len <= rx_data;
                    data_cnt  <= 0;
                    
                    if (rx_data == 0) begin
                        parse_state <= S_IDLE;  // 长度0无效
                    end else if (frame_cmd == 8'h05) begin
                        // 命令字0x05 = USB设备数据上传(含鼠标)
                        parse_state <= S_DATA;
                    end else begin
                        // 非鼠标命令,跳过数据部分
                        skip_cnt    <= rx_data;
                        parse_state <= S_SKIP;
                    end
                end
                
                // ------- 接收HID鼠标数据 -------
                S_DATA: begin
                    if (data_cnt < 4) begin
                        hid_data[data_cnt] <= rx_data;
                    end
                    
                    if (data_cnt == frame_len - 1) begin
                        // 整包接收完成
                        // 当frame_len>=4时(标准鼠标), data_cnt=3,
                        // 此时hid_data[0],[1],[2]已写入, hid_data[3]本周期写入(同周期读旧值)
                        // 所以hid_data[3]用rx_data代替
                        if (frame_len >= 3) begin
                            // 按键状态 (hid_data[0] 已在之前周期写入)
                            left_button   <= hid_data[0][0];
                            right_button  <= hid_data[0][1];
                            middle_button <= hid_data[0][2];
                            
                            // X位移: 有符号扩展 (hid_data[1] 已在之前周期写入)
                            mouse_dx <= {hid_data[1][7], hid_data[1]};
                            
                            // Y位移: 
                            if (frame_len == 3) begin
                                // 仅3字节, data_cnt==2, hid_data[2]本周期写入用rx_data
                                mouse_dy <= {rx_data[7], rx_data};
                            end else begin
                                // >=4字节, hid_data[2]已在之前周期写入
                                mouse_dy <= {hid_data[2][7], hid_data[2]};
                            end
                            
                            // HID原始字节输出 (供SPI模块读取)
                            hid_buttons <= hid_data[0];
                            hid_dx      <= hid_data[1];
                            hid_dy      <= (frame_len == 3) ? rx_data : hid_data[2];
                            hid_wheel   <= (frame_len >= 4) ? ((data_cnt == 3) ? rx_data : hid_data[3]) : 8'h00;
                            
                            mouse_data_valid <= 1;
                        end
                        
                        parse_state <= S_IDLE;
                    end else begin
                        data_cnt <= data_cnt + 1;
                    end
                end
                
                // ------- 跳过不关心的命令数据 -------
                S_SKIP: begin
                    if (skip_cnt <= 1) begin
                        parse_state <= S_IDLE;
                    end else begin
                        skip_cnt <= skip_cnt - 1;
                    end
                end
                
                default: parse_state <= S_IDLE;
            endcase
        end
    end
end

endmodule
