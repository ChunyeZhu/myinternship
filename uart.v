// ========== UART接收模块 ==========
module uart_receiver #(
    parameter CLK_FREQ = 50_000_000,    // 系统时钟频率,默认50MHz
    parameter BAUD_RATE = 57600          // 波特率
)(
    input wire clk,              // 系统时钟
    input wire rst_n,            // 复位信号,低电平有效
    input wire rx_in,            // 接收数据线
    
    output reg [7:0] rx_data,    // 接收数据
    output reg rx_data_ready     // 数据就绪标志
);

localparam BAUD_DIV = CLK_FREQ / BAUD_RATE;

// 两级同步器,防止亚稳态
reg rx_sync1, rx_sync2;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rx_sync1 <= 1'b1;
        rx_sync2 <= 1'b1;
    end else begin
        rx_sync1 <= rx_in;
        rx_sync2 <= rx_sync1;
    end
end

wire rx_filtered = rx_sync2;

reg [15:0] rx_baud_cnt;
reg [3:0] rx_bit_cnt;
reg rx_busy;

typedef enum logic [1:0] {
    RX_IDLE,
    RX_START,
    RX_DATA,
    RX_STOP
} rx_state_t;

rx_state_t rx_state;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rx_state <= RX_IDLE;
        rx_baud_cnt <= 0;
        rx_bit_cnt <= 0;
        rx_data <= 0;
        rx_data_ready <= 0;
        rx_busy <= 0;
    end else begin
        rx_data_ready <= 0;
        
        case (rx_state)
            RX_IDLE: begin
                if (!rx_filtered) begin
                    rx_state <= RX_START;
                    rx_baud_cnt <= 0;
                    rx_busy <= 1;
                end
            end
            
            RX_START: begin
                if (rx_baud_cnt < BAUD_DIV/2 - 1) begin
                    rx_baud_cnt <= rx_baud_cnt + 1;
                end else begin
                    // 在起始位中间再次确认仍为低电平
                    if (!rx_filtered) begin
                        rx_state <= RX_DATA;
                        rx_baud_cnt <= 0;
                        rx_bit_cnt <= 0;
                    end else begin
                        // 噪声误触发,回到空闲
                        rx_state <= RX_IDLE;
                        rx_busy <= 0;
                    end
                end
            end
            
            RX_DATA: begin
                if (rx_baud_cnt < BAUD_DIV - 1) begin
                    rx_baud_cnt <= rx_baud_cnt + 1;
                end else begin
                    rx_baud_cnt <= 0;
                    rx_data[rx_bit_cnt] <= rx_filtered;
                    
                    if (rx_bit_cnt == 7) begin
                        rx_state <= RX_STOP;
                    end else begin
                        rx_bit_cnt <= rx_bit_cnt + 1;
                    end
                end
            end
            
            RX_STOP: begin
                if (rx_baud_cnt < BAUD_DIV - 1) begin
                    rx_baud_cnt <= rx_baud_cnt + 1;
                end else begin
                    rx_state <= RX_IDLE;
                    if (rx_filtered) begin
                        // 停止位正确为高电平,数据有效
                        rx_data_ready <= 1;
                    end
                    // 停止位不正确则丢弃该字节
                    rx_busy <= 0;
                end
            end
        endcase
    end
end

endmodule

// ========== UART发送模块 ==========
module uart_transmitter #(
    parameter CLK_FREQ = 50_000_000,    // 系统时钟频率,默认50MHz
    parameter BAUD_RATE = 57600          // 波特率
)(
    input wire clk,              // 系统时钟
    input wire rst_n,            // 复位信号,低电平有效
    
    input wire [7:0] tx_data,    // 要发送的数据
    input wire tx_start,         // 发送启动信号
    
    output wire tx_out,          // 发送数据线
    output reg tx_busy           // 发送忙标志
);

localparam BAUD_DIV = CLK_FREQ / BAUD_RATE;

reg [15:0] tx_baud_cnt;
reg [3:0] tx_bit_cnt;
reg tx_reg;

typedef enum logic [1:0] {
    TX_IDLE,
    TX_START,
    TX_DATA,
    TX_STOP
} tx_state_t;

tx_state_t tx_state;

assign tx_out = tx_reg;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        tx_state <= TX_IDLE;
        tx_baud_cnt <= 0;
        tx_bit_cnt <= 0;
        tx_reg <= 1;
        tx_busy <= 0;
    end else begin
        case (tx_state)
            TX_IDLE: begin
                tx_reg <= 1;
                if (tx_start && !tx_busy) begin
                    tx_state <= TX_START;
                    tx_baud_cnt <= 0;
                    tx_busy <= 1;
                end
            end
            
            TX_START: begin
                tx_reg <= 0;
                if (tx_baud_cnt < BAUD_DIV - 1) begin
                    tx_baud_cnt <= tx_baud_cnt + 1;
                end else begin
                    tx_state <= TX_DATA;
                    tx_baud_cnt <= 0;
                    tx_bit_cnt <= 0;
                end
            end
            
            TX_DATA: begin
                tx_reg <= tx_data[tx_bit_cnt];
                if (tx_baud_cnt < BAUD_DIV - 1) begin
                    tx_baud_cnt <= tx_baud_cnt + 1;
                end else begin
                    tx_baud_cnt <= 0;
                    if (tx_bit_cnt == 7) begin
                        tx_state <= TX_STOP;
                    end else begin
                        tx_bit_cnt <= tx_bit_cnt + 1;
                    end
                end
            end
            
            TX_STOP: begin
                tx_reg <= 1;
                if (tx_baud_cnt < BAUD_DIV - 1) begin
                    tx_baud_cnt <= tx_baud_cnt + 1;
                end else begin
                    tx_state <= TX_IDLE;
                    tx_busy <= 0;
                end
            end
        endcase
    end
end

endmodule
