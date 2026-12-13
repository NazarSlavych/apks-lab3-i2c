// ============================================================================
// i2c_clk_div — дільник тактової частоти для I2C.
// Формує одноактний імпульс tick з частотою 4*F_SCL: кожен біт I2C
// ділиться на 4 фази (SCL low / rise / high / fall), тому чотири тики = 1 біт.
// ============================================================================
module i2c_clk_div #(
    parameter integer CLK_FREQ = 50_000_000,  // системна частота, Гц
    parameter integer SCL_FREQ = 100_000      // частота шини SCL, Гц (Standard mode)
) (
    input  wire clk,      // системний такт
    input  wire rst,      // синхронне скидання, активний 1
    input  wire enable,   // дозвіл роботи (дільник стоїть у режимі IDLE)
    output reg  tick      // імпульс тривалістю 1 такт, 4 рази за період SCL
);
    localparam integer DIV = CLK_FREQ / (4 * SCL_FREQ);   // 125 для 50 МГц / 100 кГц
    localparam integer W   = $clog2(DIV);

    reg [W-1:0] cnt;  // лічильник тактів у межах однієї фази

    always @(posedge clk) begin
        if (rst || !enable) begin
            cnt  <= 0;
            tick <= 1'b0;
        end else if (cnt == DIV - 1) begin
            cnt  <= 0;
            tick <= 1'b1;
        end else begin
            cnt  <= cnt + 1'b1;
            tick <= 1'b0;
        end
    end
endmodule
