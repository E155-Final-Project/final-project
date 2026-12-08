// fpga_b_top_tb.sv
// Self-checking testbench for fpga_b_top.
// Verifies that APPEND / CLEAR frames land on the correct physical digit
// (Module A vs Module B, DIG1..DIG4) with the correct 14-segment pattern.


`timescale 1ns/1ps

// --------------------------------------------------------------------------
// Simulation stub for the iCE40 oscillator primitive.
// CLKHF_DIV = "0b01" -> 24 MHz on real silicon; match period here.
// --------------------------------------------------------------------------
module SB_HFOSC #(parameter CLKHF_DIV = "0b01") (
    output logic CLKHF,
    input  logic CLKHFPU,
    input  logic CLKHFEN
);
    initial CLKHF = 1'b0;
    always #20.833 CLKHF = ~CLKHF;      // ~24 MHz
endmodule


module fpga_b_top_tb;

    // ---------------- DUT I/O ----------------
    logic       sck, mosi, cs_n;
    logic       btn_del, btn_space;
    logic [6:0] seg;
    logic [7:0] dig_a, dig_b;
    logic       sck_out, mosi_out, cs_n_out;
    logic       lat_probe;

    fpga_b_top #(.DEMO_MODE(1'b0)) dut (
        .sck       (sck),
        .mosi      (mosi),
        .cs_n      (cs_n),
        .btn_del   (btn_del),
        .btn_space (btn_space),
        .seg       (seg),
        .dig_a     (dig_a),
        .dig_b     (dig_b),
        .sck_out   (sck_out),
        .mosi_out  (mosi_out),
        .cs_n_out  (cs_n_out),
        .lat_probe (lat_probe)
    );

    // ---------------- Reference ROM (TB-side golden) ----------------
    logic [7:0]  ref_ascii;
    logic [14:0] ref_segs;
    seg_rom u_ref (.ascii (ref_ascii), .segs (ref_segs));

    // ---------------- Scorekeeping ----------------
    int pass_count = 0;
    int fail_count = 0;

    // ---------------- SPI master task (Mode 0, LSB-first) ----------------
    // Two bytes per cs_n-low: [cmd][data], LSB first on wire.
    task automatic spi_send(input logic [7:0] cmd, input logic [7:0] data_byte);
        logic [15:0] frame;
        begin
            frame = {data_byte, cmd};   // frame[0]=cmd[0] goes out first
            sck  = 1'b0;
            mosi = 1'b0;
            #200;
            cs_n = 1'b0;
            #500;
            for (int i = 0; i < 16; i++) begin
                mosi = frame[i];
                #250; sck = 1'b1;
                #250; sck = 1'b0;
            end
            #500;
            cs_n = 1'b1;
            #5000;     // let synchronizer + frame_valid propagate into char_shift
        end
    endtask

    // ---------------- Capture a digit's full 14-bit pattern ----------------
    // Waits one full scan period if necessary. Samples seg during each bank's
    // active phase for the target (module_sel, digit) and returns {bank1, bank0}.
    task automatic capture_digit(input  int module_sel,       // 0 = A, 1 = B
                                   input  int digit,            // 0..3 = DIG1..DIG4
                                   output logic [13:0] pattern);
        logic [6:0] bank0, bank1;
        int bit0, bit1, timeout;
        begin
            bit0 = digit * 2;
            bit1 = digit * 2 + 1;
            bank0 = 7'h0; bank1 = 7'h0;

            // Wait for bank 0 (upper common), then sample.
            timeout = 400_000;
            while (timeout > 0 &&
                   !((module_sel == 0 && dig_a[bit0]) ||
                     (module_sel == 1 && dig_b[bit0]))) begin
                @(posedge dut.clk); timeout--;
            end
            @(posedge dut.clk);
            bank0 = seg;

            // Wait for bank 1 (lower common).
            timeout = 400_000;
            while (timeout > 0 &&
                   !((module_sel == 0 && dig_a[bit1]) ||
                     (module_sel == 1 && dig_b[bit1]))) begin
                @(posedge dut.clk); timeout--;
            end
            @(posedge dut.clk);
            bank1 = seg;

            pattern = {bank1, bank0};
        end
    endtask

    // ---------------- One check: sample and compare ----------------
    task automatic check_digit(input string          label,
                                input int             module_sel,
                                input int             digit,
                                input logic [7:0]     expected_char);
        logic [13:0] got, want;
        string       mod_name;
        begin
            capture_digit(module_sel, digit, got);
            ref_ascii = expected_char;
            #1;
            want = ref_segs[13:0];
            mod_name = (module_sel == 0) ? "A" : "B";

            if (got === want) begin
                $display("[PASS] %-18s module %s DIG%0d '%c' segs=14'h%04h",
                         label, mod_name, digit+1, expected_char, got);
                pass_count++;
            end else begin
                $display("[FAIL] %-18s module %s DIG%0d '%c' expected 14'h%04h got 14'h%04h",
                         label, mod_name, digit+1, expected_char, want, got);
                fail_count++;
            end
        end
    endtask

    // ---------------- Confirm commons are one-hot ----------------
    // At any instant where any common is HIGH, no other common may be HIGH.
    int onehot_violations = 0;
    always @(posedge dut.clk) begin
        if (($countones(dig_a) + $countones(dig_b)) > 1) begin
            onehot_violations++;
        end
    end

    // ---------------- Main Functionality Check ----------------
    initial begin
        sck       = 1'b0;
        mosi      = 1'b0;
        cs_n      = 1'b1;
        btn_del   = 1'b1;
        btn_space = 1'b1;

        // Power-on reset is 15 clocks; wait well past that + one full phase blank.
        #10_000;

        $display("");
        $display("=== Test 1: reset state is all spaces ===");
        check_digit("reset.A1",  0, 0, " ");
        check_digit("reset.A4",  0, 3, " ");
        check_digit("reset.B1",  1, 0, " ");
        check_digit("reset.B4",  1, 3, " ");

        $display("");
        $display("=== Test 2: APPEND '7' lands on Module B DIG4 (newest) ===");
        spi_send(8'h01, "7");
        check_digit("append1.B4", 1, 3, "7");
        check_digit("append1.B3", 1, 2, " ");
        check_digit("append1.A4", 0, 3, " ");

        $display("");
        $display("=== Test 3: APPEND '0','1','A' rolls the log ===");
        spi_send(8'h01, "0");
        spi_send(8'h01, "1");
        spi_send(8'h01, "A");
        // chars now: [sp,sp,sp,sp,'7','0','1','A']
        check_digit("roll.B4", 1, 3, "A");
        check_digit("roll.B3", 1, 2, "1");
        check_digit("roll.B2", 1, 1, "0");
        check_digit("roll.B1", 1, 0, "7");
        check_digit("roll.A4", 0, 3, " ");

        $display("");
        $display("=== Test 4: CLEAR blanks everything ===");
        spi_send(8'h02, 8'h00);
        check_digit("clear.A1", 0, 0, " ");
        check_digit("clear.A4", 0, 3, " ");
        check_digit("clear.B1", 1, 0, " ");
        check_digit("clear.B4", 1, 3, " ");

        $display("");
        $display("=== Test 5: fill all 8 digits with '1'..'8' ===");
        spi_send(8'h01, "1");
        spi_send(8'h01, "2");
        spi_send(8'h01, "3");
        spi_send(8'h01, "4");
        spi_send(8'h01, "5");
        spi_send(8'h01, "6");
        spi_send(8'h01, "7");
        spi_send(8'h01, "8");
        // chars[0..7] = '1'..'8'
        check_digit("fill.A1", 0, 0, "1");
        check_digit("fill.A2", 0, 1, "2");
        check_digit("fill.A3", 0, 2, "3");
        check_digit("fill.A4", 0, 3, "4");
        check_digit("fill.B1", 1, 0, "5");
        check_digit("fill.B2", 1, 1, "6");
        check_digit("fill.B3", 1, 2, "7");
        check_digit("fill.B4", 1, 3, "8");

        $display("");
        $display("=== Test 6: APPEND '9' drops '1' and shifts everything left ===");
        spi_send(8'h01, "9");
        // chars[0..7] = '2','3','4','5','6','7','8','9'
        check_digit("shift.A1", 0, 0, "2");
        check_digit("shift.A4", 0, 3, "5");
        check_digit("shift.B1", 1, 0, "6");
        check_digit("shift.B4", 1, 3, "9");

        $display("");
        $display("=== Test 7: APPEND of a letter uses non-G0 segments (14-seg) ===");
        spi_send(8'h02, 8'h00);         // clear first
        spi_send(8'h01, "M");           // 'M' uses bits H and K (bits 8 and 10)
        check_digit("letter.B4", 1, 3, "M");

        // Summary
        $display("");
        $display("====================================================");
        $display("  one-hot violations (dig_a/dig_b combined): %0d", onehot_violations);
        $display("  TOTAL: %0d passed, %0d failed", pass_count, fail_count);
        if (fail_count == 0 && onehot_violations == 0)
            $display("ALL TESTS PASSED");
        else
            $display("TESTS FAILED");

        #10_000;
        $finish;
    end

endmodule
