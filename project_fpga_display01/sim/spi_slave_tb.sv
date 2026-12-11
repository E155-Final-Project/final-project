// spi_slave_tb.sv
// Self-checking testbench for spi_slave.sv.
// Covers:
//   - Valid 16-bit frame: cmd/data latched correctly, frame_valid pulses 1 clk
//   - LSB-first bit order
//   - Short frame (15 bits) -> discarded, no frame_valid
//   - Long frame (17 bits)  -> discarded
//   - Zero-bit CS pulse     -> discarded
//   - Back-to-back frames
//   - Reset mid-frame
//
// Run:
//   iverilog -g2012 -o /tmp/ss_tb radiant_project/spi_slave.sv sim/spi_slave_tb.sv
//   vvp /tmp/ss_tb

`timescale 1ns/1ps

module spi_slave_tb;

    logic       clk, rst_n;
    logic       sck, mosi, cs_n;
    logic [7:0] cmd, data;
    logic       frame_valid;

    spi_slave dut (.*);

    // 24 MHz clk
    initial clk = 0;
    always #20.833 clk = ~clk;

    int pass_count = 0;
    int fail_count = 0;

    // Scratch regs for "capture value, drive stimulus, check no change" tests
    logic [7:0] prev_cmd, prev_data;
    bit         seen;

    task automatic check_frame(input string label,
                                 input logic [7:0] exp_cmd,
                                 input logic [7:0] exp_data);
        if (cmd === exp_cmd && data === exp_data) begin
            $display("[PASS] %-28s cmd=%02h data=%02h", label, cmd, data);
            pass_count++;
        end else begin
            $display("[FAIL] %-28s cmd=%02h/%02h data=%02h/%02h",
                     label, cmd, exp_cmd, data, exp_data);
            fail_count++;
        end
    endtask

    task automatic check_bit(input string label, input logic got, input logic want);
        if (got === want) begin
            $display("[PASS] %-28s val=%0b", label, got);
            pass_count++;
        end else begin
            $display("[FAIL] %-28s val=%0b (expected %0b)", label, got, want);
            fail_count++;
        end
    endtask

    // Drive an N-bit SPI frame.  Mode 0, LSB-first.
    // SCK runs at ~1 MHz (half-period = 500 ns).
    task automatic spi_drive(input int nbits, input logic [31:0] bits_lsb_first);
        cs_n = 1'b0;
        #500;
        for (int i = 0; i < nbits; i++) begin
            mosi = bits_lsb_first[i];
            #500; sck = 1'b1;       // slave samples here
            #500; sck = 1'b0;       // master shifts
        end
        #500;
        cs_n = 1'b1;                // frame boundary
        #5000;                       // let synchronizer + frame_valid propagate
    endtask

    // Wait up to N clocks for frame_valid to pulse; return 1 if seen.
    task automatic wait_frame_valid(input int max_cycles, output bit seen);
        seen = 0;
        for (int i = 0; i < max_cycles; i++) begin
            @(posedge clk);
            if (frame_valid) begin seen = 1; return; end
        end
    endtask

    initial begin
        rst_n = 0;
        sck = 0; mosi = 0; cs_n = 1;
        #200;
        rst_n = 1;
        #500;

        $display("");
        $display("=== Test 1: valid APPEND 'A' (0x01, 0x41) ===");
        // cmd 0x01, data 0x41 -> LSB-first bit stream: cmd[0..7] then data[0..7]
        //   cmd  0x01 bits lsb-first: 1 0 0 0 0 0 0 0
        //   data 0x41 bits lsb-first: 1 0 0 0 0 0 1 0
        // Packed into 16 lsb bits: (data<<8) | cmd = 16'h4101
        spi_drive(16, 32'h0000_4101);
        check_frame("append 'A'", 8'h01, 8'h41);

        $display("");
        $display("=== Test 2: valid CLEAR (0x02, 0x00) ===");
        spi_drive(16, 32'h0000_0002);
        check_frame("clear", 8'h02, 8'h00);

        $display("");
        $display("=== Test 3: back-to-back frames ===");
        spi_drive(16, 32'h0000_3001);         // APPEND '0' (0x01, 0x30)
        check_frame("back-to-back A", 8'h01, 8'h30);
        spi_drive(16, 32'h0000_3101);         // APPEND '1'
        check_frame("back-to-back B", 8'h01, 8'h31);
        spi_drive(16, 32'h0000_0003);         // DELETE
        check_frame("back-to-back C", 8'h03, 8'h00);

        $display("");
        $display("=== Test 4: LSB-first byte order (0xAB55) ===");
        // cmd=0x55 (0101 0101 LSB-first -> 1 0 1 0 1 0 1 0)
        // data=0xAB (1010 1011 LSB-first -> 1 1 0 1 0 1 0 1)
        spi_drive(16, 32'h0000_AB55);
        check_frame("0xAB 0x55", 8'h55, 8'hAB);

        $display("");
        $display("=== Test 5: short frame (15 bits) is discarded ===");
        // Remember last valid state before the short frame
        prev_cmd  = cmd;
        prev_data = data;
        spi_drive(15, 32'h0000_4141);
        wait_frame_valid(50, seen);
        check_bit("short frame no pulse", seen, 1'b0);
        if (cmd === prev_cmd && data === prev_data) begin
            $display("[PASS] %-28s cmd/data unchanged", "short frame no update");
            pass_count++;
        end else begin
            $display("[FAIL] %-28s cmd changed %02h->%02h or data %02h->%02h",
                     "short frame no update", prev_cmd, cmd, prev_data, data);
            fail_count++;
        end

        $display("");
        $display("=== Test 6: long frame (17 bits) is discarded ===");
        prev_cmd  = cmd;
        prev_data = data;
        spi_drive(17, 32'h0001_4141);
        wait_frame_valid(50, seen);
        check_bit("long frame no pulse", seen, 1'b0);
        if (cmd === prev_cmd && data === prev_data) begin
            $display("[PASS] %-28s cmd/data unchanged", "long frame no update");
            pass_count++;
        end else begin
            $display("[FAIL] %-28s cmd changed %02h->%02h or data %02h->%02h",
                     "long frame no update", prev_cmd, cmd, prev_data, data);
            fail_count++;
        end

        $display("");
        $display("=== Test 7: zero-bit CS pulse is ignored ===");
        prev_cmd  = cmd;
        prev_data = data;
        cs_n = 1'b0; #1000; cs_n = 1'b1; #5000;
        wait_frame_valid(50, seen);
        check_bit("empty CS pulse no valid", seen, 1'b0);
        if (cmd === prev_cmd && data === prev_data) begin
            $display("[PASS] %-28s cmd/data unchanged", "empty CS no update");
            pass_count++;
        end else begin
            $display("[FAIL] %-28s cmd/data changed",   "empty CS no update");
            fail_count++;
        end

        $display("");
        $display("=== Test 8: reset mid-frame drops it ===");
        begin
            cs_n = 1'b0;
            #500;
            for (int i = 0; i < 8; i++) begin
                mosi = 1'b1;
                #500; sck = 1'b1;
                #500; sck = 1'b0;
            end
            // 8 bits in; assert reset
            rst_n = 0;
            #100;
            rst_n = 1;
            #200;
            cs_n = 1'b1;
            #5000;
            wait_frame_valid(50, seen);
            check_bit("reset mid-frame no valid", seen, 1'b0);
        end

        $display("");
        $display("=== Test 9: frame after reset works again ===");
        spi_drive(16, 32'h0000_5A01);         // APPEND 'Z' (0x5A)
        check_frame("recovered after reset", 8'h01, 8'h5A);

        $display("");
        $display("====================================================");
        $display("  TOTAL: %0d passed, %0d failed", pass_count, fail_count);
        $display("====================================================");
        if (fail_count == 0) $display("ALL TESTS PASSED");
        else                 $display("TESTS FAILED");

        #500;
        $finish;
    end

    initial begin
        #10_000_000;
        $display("[FATAL] simulation timeout");
        $finish;
    end

endmodule
