# Lab 3 — I2C Master (Verilog), variant 20

Author: Slavych Nazar, KI-406.

* `rtl/` — `i2c_clk_div.v`, `i2c_tx.v` (transmitter), `i2c_rx.v` (receiver), `i2c_master.v` (FSM, open-drain SDA/SCL)
* `tb/` — `tb_i2c_master.v` (testbench), `i2c_slave_model.v` (behavioural slave @0x50)

## Simulation (Icarus Verilog)
```
iverilog -g2012 -o sim.vvp tb/tb_i2c_master.v tb/i2c_slave_model.v rtl/*.v
vvp sim.vvp        # -> ALL TESTS PASSED, waveform i2c.vcd
gtkwave i2c.vcd
```

## Synthesis (iCE40HX8K)
```
yosys -p "read_verilog rtl/*.v; synth_ice40 -top i2c_master -json i2c.json"
nextpnr-ice40 --hx8k --package ct256 --json i2c.json --pcf-allow-unconstrained --freq 50
```
Result: 124 LC (97 LUT4, 64 FF), Fmax 149.34 MHz (PASS at 50 MHz).

![write](docs/img/write_c.png)
![read](docs/img/read_c.png)
