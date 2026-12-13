// ============================================================================
// tb_i2c_master — тестбенч I2C Master.
// Генерує CLK 50 МГц і RESET, підключає master і slave-модель до шини з
// підтягувальними резисторами та перевіряє 4 сценарії:
//   1) читання з адреси 0x50  -> очікуємо 0xA5 (початкове значення slave)
//   2) запис 0x3C за адресою 0x50 -> slave зберігає 0x3C, ACK
//   3) читання з 0x50 -> очікуємо 0x3C (перевірка Tx + Rx разом)
//   4) запис за неіснуючою адресою 0x23 -> ack_error = 1 (NACK)
// ============================================================================
`timescale 1ns/1ps
module tb_i2c_master;
    localparam integer CLK_FREQ = 50_000_000;
    localparam integer SCL_FREQ = 100_000;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg        start = 1'b0;
    reg        rw = 1'b0;
    reg  [6:0] addr = 7'h00;
    reg  [7:0] wdata = 8'h00;
    wire [7:0] rdata;
    wire       busy, done, ack_error;

    // шина I2C з підтягувальними резисторами
    tri1 sda;
    tri1 scl;

    always #10 clk = ~clk;   // 50 МГц

    i2c_master #(.CLK_FREQ(CLK_FREQ), .SCL_FREQ(SCL_FREQ)) dut (
        .clk(clk), .rst(rst), .start(start), .rw(rw), .addr(addr),
        .wdata(wdata), .rdata(rdata), .busy(busy), .done(done),
        .ack_error(ack_error), .sda(sda), .scl(scl)
    );

    i2c_slave_model #(.ADDR(7'h50)) slave (.sda(sda), .scl(scl));

    integer errors = 0;

    task run(input r, input [6:0] a, input [7:0] d);
        begin
            @(posedge clk);
            rw = r; addr = a; wdata = d; start = 1'b1;
            @(posedge clk);
            start = 1'b0;
            @(posedge done);
            @(posedge clk);
        end
    endtask

    task check(input cond, input [8*48-1:0] name);
        begin
            if (cond) $display("[PASS] %0s", name);
            else begin $display("[FAIL] %0s", name); errors = errors + 1; end
        end
    endtask

    initial begin
        $timeformat(-6, 2, " us", 10);
        $dumpfile("i2c.vcd");
        $dumpvars(0, tb_i2c_master);

        repeat (5) @(posedge clk);
        rst = 1'b0;
        repeat (5) @(posedge clk);

        // 1) READ 0x50
        run(1'b1, 7'h50, 8'h00);
        $display("t=%t  READ  addr=0x50 -> rdata=0x%02h ack_error=%0d", $time, rdata, ack_error);
        check(!ack_error && rdata == 8'hA5, "1: read 0x50 returns 0xA5");

        #20000;
        // 2) WRITE 0x3C -> 0x50
        run(1'b0, 7'h50, 8'h3C);
        $display("t=%t  WRITE addr=0x50 data=0x3C ack_error=%0d slave.mem=0x%02h", $time, ack_error, slave.mem);
        check(!ack_error && slave.mem == 8'h3C, "2: write 0x3C to 0x50");

        #20000;
        // 3) READ 0x50
        run(1'b1, 7'h50, 8'h00);
        $display("t=%t  READ  addr=0x50 -> rdata=0x%02h ack_error=%0d", $time, rdata, ack_error);
        check(!ack_error && rdata == 8'h3C, "3: read back 0x3C");

        #20000;
        // 4) WRITE -> wrong address 0x23
        run(1'b0, 7'h23, 8'h55);
        $display("t=%t  WRITE addr=0x23 ack_error=%0d", $time, ack_error);
        check(ack_error == 1'b1, "4: NACK from absent address 0x23");

        #20000;
        check(slave.starts == 4 && slave.stops == 4, "5: 4 START and 4 STOP on bus");
        $display("START=%0d STOP=%0d", slave.starts, slave.stops);
        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("TESTS FAILED: %0d", errors);
        $finish;
    end

    // захист від зависання
    initial begin #5_000_000; $display("TIMEOUT"); $finish; end
endmodule
