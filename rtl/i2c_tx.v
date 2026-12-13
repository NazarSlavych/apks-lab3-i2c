// ============================================================================
// i2c_tx — передавач байта (зсувний регістр MSB-first).
// Використовується master-ом для передачі адреси+R/W та байта даних.
// load  — записує новий байт; shift — зсуває на 1 біт після такту SCL.
// bit_out — поточний біт, який master виставляє на SDA, поки SCL = 0.
// ============================================================================
module i2c_tx (
    input  wire       clk,
    input  wire       rst,
    input  wire       load,     // завантажити data_in у зсувний регістр
    input  wire [7:0] data_in,  // байт для передачі
    input  wire       shift,    // зсув на наступний біт
    output wire       bit_out   // старший біт регістра -> лінія SDA
);
    reg [7:0] sr;  // зсувний регістр передавача

    always @(posedge clk) begin
        if (rst)        sr <= 8'hFF;
        else if (load)  sr <= data_in;
        else if (shift) sr <= {sr[6:0], 1'b1};
    end

    assign bit_out = sr[7];
endmodule
