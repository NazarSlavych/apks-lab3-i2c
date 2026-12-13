// ============================================================================
// i2c_rx — приймач байта (зсувний регістр MSB-first).
// sample — фіксує стан SDA у середині високого рівня SCL (дані стабільні).
// Після 8 вибірок data_out містить прийнятий байт.
// ============================================================================
module i2c_rx (
    input  wire       clk,
    input  wire       rst,
    input  wire       clear,    // очищення перед прийомом нового байта
    input  wire       sample,   // імпульс вибірки біта
    input  wire       sda_in,   // поточний рівень лінії SDA
    output reg  [7:0] data_out  // прийнятий байт
);
    always @(posedge clk) begin
        if (rst || clear) data_out <= 8'h00;
        else if (sample)  data_out <= {data_out[6:0], sda_in};
    end
endmodule
