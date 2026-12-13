// ============================================================================
// i2c_slave_model — поведінкова модель I2C slave для тестбенча.
// Імітує зовнішній пристрій (наприклад, EEPROM/датчик) з 7-бітною адресою.
// Запис: зберігає прийнятий байт у регістр mem.  Читання: передає mem.
// На чужу адресу не відповідає (лінія SDA лишається 1 => NACK).
// ============================================================================
module i2c_slave_model #(
    parameter [6:0] ADDR = 7'h50
) (
    inout wire sda,
    input wire scl
);
    reg        sda_oe = 1'b0;          // 1 — slave тягне SDA до 0
    assign sda = sda_oe ? 1'b0 : 1'bz;

    reg [7:0] mem       = 8'hA5;       // внутрішній регістр пристрою
    reg [7:0] shift;                   // прийнятий байт
    integer   i;
    integer   starts = 0, stops = 0;   // лічильники умов START/STOP

    // Детектор STOP: SDA 0->1 при SCL=1
    always @(posedge sda) if (scl === 1'b1 && starts > stops) stops = stops + 1;

    // Обробка однієї транзакції після виявленого START
    task automatic handle_transaction;
        begin
            // ---- прийом адреси + R/W ----
            for (i = 7; i >= 0; i = i - 1) begin
                @(posedge scl); shift[i] = sda;
            end
            @(negedge scl);
            if (shift[7:1] == ADDR) begin        // чужа адреса — мовчимо (NACK)
                sda_oe = 1'b1;                   // ACK
                @(negedge scl);
                sda_oe = 1'b0;

                if (shift[0] == 1'b0) begin
                    // ---- WRITE: прийом байта даних ----
                    for (i = 7; i >= 0; i = i - 1) begin
                        @(posedge scl); shift[i] = sda;
                    end
                    @(negedge scl);
                    mem    = shift;
                    sda_oe = 1'b1;               // ACK на дані
                    @(negedge scl);
                    sda_oe = 1'b0;
                end else begin
                    // ---- READ: передача байта mem ----
                    for (i = 7; i >= 0; i = i - 1) begin
                        sda_oe = ~mem[i];
                        @(negedge scl);
                    end
                    sda_oe = 1'b0;               // відпустити для NACK master-а
                end
            end
        end
    endtask

    initial begin
        forever begin
            // ---- очікування START: SDA 1->0 при SCL=1 ----
            @(negedge sda);
            if (scl === 1'b1) begin
                starts = starts + 1;
                handle_transaction;
            end
        end
    end
endmodule
