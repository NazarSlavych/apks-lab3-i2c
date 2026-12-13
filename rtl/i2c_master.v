// ============================================================================
// i2c_master — I2C Master (Standard mode, 7-бітна адреса, 1 байт за транзакцію)
//
// Транзакція запису : S | ADDR[6:0] W | ACK | DATA[7:0] | ACK  | P
// Транзакція читання: S | ADDR[6:0] R | ACK | DATA[7:0] | NACK | P
//
// Лінії SDA/SCL — відкритий стік: master лише притягує їх до 0 або відпускає
// (Z), високий рівень забезпечують підтягувальні резистори на шині.
// Кожен біт ділиться на 4 фази (phase 0..3), які задає i2c_clk_div:
//   0 — SCL=0, master змінює SDA;  1 — SCL піднімається;
//   2 — SCL=1, дані стабільні, вибірка; 3 — SCL опускається.
// ============================================================================
module i2c_master #(
    parameter integer CLK_FREQ = 50_000_000,
    parameter integer SCL_FREQ = 100_000
) (
    input  wire       clk,        // системний такт
    input  wire       rst,        // синхронне скидання, активний 1
    // ---- інтерфейс користувача ----
    input  wire       start,      // імпульс запуску транзакції
    input  wire       rw,         // 0 — запис, 1 — читання
    input  wire [6:0] addr,       // 7-бітна адреса slave
    input  wire [7:0] wdata,      // байт для запису
    output wire [7:0] rdata,      // прочитаний байт
    output reg        busy,       // транзакція виконується
    output reg        done,       // імпульс завершення (1 такт)
    output reg        ack_error,  // slave не відповів ACK
    // ---- шина I2C (open-drain) ----
    inout  wire       sda,
    inout  wire       scl
);
    // ---------------- стани автомата (FSM) ----------------
    localparam [3:0]
        S_IDLE      = 4'd0,   // шина вільна, SDA=SCL=1
        S_START     = 4'd1,   // умова START: SDA 1->0 при SCL=1
        S_ADDR      = 4'd2,   // передача 7 біт адреси + R/W (через i2c_tx)
        S_ADDR_ACK  = 4'd3,   // прийом ACK від slave після адреси
        S_WRITE     = 4'd4,   // передача байта даних (через i2c_tx)
        S_WRITE_ACK = 4'd5,   // прийом ACK після даних
        S_READ      = 4'd6,   // прийом байта даних (через i2c_rx)
        S_READ_ACK  = 4'd7,   // master видає NACK (останній байт)
        S_STOP      = 4'd8;   // умова STOP: SDA 0->1 при SCL=1

    reg  [3:0] state;
    reg  [1:0] phase;      // фаза всередині біта (0..3)
    reg  [2:0] bit_cnt;    // лічильник біт у байті (7..0)
    reg        rw_r;       // зафіксований напрям транзакції
    reg  [7:0] wdata_r;    // зафіксований байт для запису

    reg        sda_low;    // 1 — тягнути SDA до 0, 0 — відпустити (Z)
    reg        scl_low;    // 1 — тягнути SCL до 0, 0 — відпустити (Z)

    // ---------------- open-drain виходи ----------------
    assign sda = sda_low ? 1'b0 : 1'bz;
    assign scl = scl_low ? 1'b0 : 1'bz;
    wire   sda_in = sda;   // читання лінії (з урахуванням pull-up)

    // ---------------- дільник частоти ----------------
    wire tick;
    i2c_clk_div #(.CLK_FREQ(CLK_FREQ), .SCL_FREQ(SCL_FREQ)) u_div (
        .clk(clk), .rst(rst), .enable(busy), .tick(tick)
    );

    // ---------------- передавач і приймач ----------------
    reg  tx_load, tx_shift, rx_clear, rx_sample;
    reg  [7:0] tx_data;
    wire tx_bit;

    i2c_tx u_tx (.clk(clk), .rst(rst), .load(tx_load), .data_in(tx_data),
                 .shift(tx_shift), .bit_out(tx_bit));

    i2c_rx u_rx (.clk(clk), .rst(rst), .clear(rx_clear), .sample(rx_sample),
                 .sda_in(sda_in), .data_out(rdata));

    // ---------------- основний автомат ----------------
    always @(posedge clk) begin
        // імпульсні сигнали за замовчуванням
        tx_load   <= 1'b0;
        tx_shift  <= 1'b0;
        rx_clear  <= 1'b0;
        rx_sample <= 1'b0;
        done      <= 1'b0;

        if (rst) begin
            state     <= S_IDLE;
            phase     <= 2'd0;
            bit_cnt   <= 3'd7;
            busy      <= 1'b0;
            ack_error <= 1'b0;
            sda_low   <= 1'b0;
            scl_low   <= 1'b0;
            rw_r      <= 1'b0;
            wdata_r   <= 8'h00;
            tx_data   <= 8'hFF;
        end else begin
            case (state)
            // ------------------------------------------------------------
            S_IDLE: begin
                sda_low <= 1'b0;
                scl_low <= 1'b0;
                if (start) begin
                    busy      <= 1'b1;
                    ack_error <= 1'b0;
                    rw_r      <= rw;
                    wdata_r   <= wdata;
                    tx_data   <= {addr, rw};   // перший байт: адреса + R/W
                    tx_load   <= 1'b1;
                    rx_clear  <= 1'b1;
                    phase     <= 2'd0;
                    state     <= S_START;
                end
            end
            // ------------------------------------------------------------
            S_START: if (tick) begin
                case (phase)
                    2'd0: begin sda_low <= 1'b0; scl_low <= 1'b0; end // шина вільна
                    2'd1: sda_low <= 1'b1;                            // SDA 1->0 при SCL=1
                    2'd2: scl_low <= 1'b1;                            // SCL -> 0
                    2'd3: begin bit_cnt <= 3'd7; state <= S_ADDR; end
                endcase
                phase <= phase + 1'b1;
            end
            // ------------------------------------------------------------
            S_ADDR, S_WRITE: if (tick) begin
                case (phase)
                    2'd0: sda_low <= ~tx_bit;   // виставити біт, поки SCL=0
                    2'd1: scl_low <= 1'b0;      // SCL -> 1
                    2'd2: ;                     // SCL=1, slave читає біт
                    2'd3: begin
                        scl_low  <= 1'b1;       // SCL -> 0
                        tx_shift <= 1'b1;       // наступний біт
                        if (bit_cnt == 0)
                            state <= (state == S_ADDR) ? S_ADDR_ACK : S_WRITE_ACK;
                        else
                            bit_cnt <= bit_cnt - 1'b1;
                    end
                endcase
                phase <= phase + 1'b1;
            end
            // ------------------------------------------------------------
            S_ADDR_ACK, S_WRITE_ACK: if (tick) begin
                case (phase)
                    2'd0: sda_low <= 1'b0;      // відпустити SDA для ACK
                    2'd1: scl_low <= 1'b0;      // SCL -> 1
                    2'd2: if (sda_in) ack_error <= 1'b1;  // 1 = NACK
                    2'd3: begin
                        scl_low <= 1'b1;
                        bit_cnt <= 3'd7;
                        if (ack_error || state == S_WRITE_ACK)
                            state <= S_STOP;
                        else if (rw_r)
                            state <= S_READ;
                        else begin
                            tx_data <= wdata_r;     // другий байт: дані
                            tx_load <= 1'b1;
                            state   <= S_WRITE;
                        end
                    end
                endcase
                phase <= phase + 1'b1;
            end
            // ------------------------------------------------------------
            S_READ: if (tick) begin
                case (phase)
                    2'd0: sda_low <= 1'b0;          // SDA керує slave
                    2'd1: scl_low <= 1'b0;          // SCL -> 1
                    2'd2: rx_sample <= 1'b1;        // вибірка біта
                    2'd3: begin
                        scl_low <= 1'b1;
                        if (bit_cnt == 0) state <= S_READ_ACK;
                        else bit_cnt <= bit_cnt - 1'b1;
                    end
                endcase
                phase <= phase + 1'b1;
            end
            // ------------------------------------------------------------
            S_READ_ACK: if (tick) begin
                case (phase)
                    2'd0: sda_low <= 1'b0;      // NACK: SDA=1 — останній байт
                    2'd1: scl_low <= 1'b0;
                    2'd2: ;
                    2'd3: begin scl_low <= 1'b1; state <= S_STOP; end
                endcase
                phase <= phase + 1'b1;
            end
            // ------------------------------------------------------------
            S_STOP: if (tick) begin
                case (phase)
                    2'd0: sda_low <= 1'b1;      // SDA=0, поки SCL=0
                    2'd1: scl_low <= 1'b0;      // SCL -> 1
                    2'd2: sda_low <= 1'b0;      // SDA 0->1 при SCL=1 = STOP
                    2'd3: begin
                        busy  <= 1'b0;
                        done  <= 1'b1;
                        state <= S_IDLE;
                    end
                endcase
                phase <= phase + 1'b1;
            end
            default: state <= S_IDLE;
            endcase
        end
    end
endmodule
