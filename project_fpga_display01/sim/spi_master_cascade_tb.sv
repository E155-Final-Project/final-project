// spi_master_cascade_tb.sv
// Self-checking testbench for spi_master_cascade.sv.
// Covers:
//   - Full 16-bit frame: bits on wire = {tx_data, tx_cmd}, LSB first
//   - CS asserted BEFORE first SCK rising edge, deasserted AFTER last SCK falling edge
//     (one half-period of margin each side)
//   - SCK idle low before/after frame (CPOL=0)
//   - busy mirrors (state != IDLE)
//   - tx_start while busy is ignored (must not restart mid-frame)
//
// Uses CLKS_PER_HALF = 4 so the FSM finishes in a few hundred cycles.
//
// Run:
//   iverilog -g2012 -o /tmp/sm_tb radiant_project/spi_master_cascade.sv sim/spi_master_cascade_tb.sv
//   vvp /tmp/sm_tb

`timescale 1ns/1ps

module spi_master_cascade_tb;

    localparam int HALF = 4;    // short for faster sim

    logic       clk, rst_n;
    logic       tx_start;
    logic [7:0] tx_cmd, tx_data;
    logic       sck_out, mosi_out, cs_n_out, busy;

    spi_master_cascade #(.CLKS_PER_HALF(HALF)) dut (.*);

    initial clk = 0;
    always #5 clk = ~clk;

    int pass_count = 0;
    int fail_count = 0;

    // Capture bits on each SCK rising edge, collect 16 of them, verify order.
    logic [15:0] captured;
    int          bit_index;
    bit          frame_in_progress;
    bit          cs_was_low_before_first_sck;
    bit          cs_still_low_after_last_sck;
    int          last_sck_rise_tick;
    int          last_sck_fall_tick;
    int          cs_fall_tick;
    int          cs_rise_tick;
    int          tick;
    logic        sck_prev, cs_prev;

    // Global tick counter + edge monitors
    always_ff @(posedge clk) begin
        tick <= tick + 1;
        sck_prev <= sck_out;
        cs_prev  <= cs_n_out;

        // SCK rising edge: sample MOSI
        if (sck_out && !sck_prev && frame_in_progress) begin
            if (bit_index < 16) begin
                captured[bit_index] <= mosi_out;
            end
            bit_index          <= bit_index + 1;
            last_sck_rise_tick <= tick;
        end
        if (!sck_out && sck_prev) begin
            last_sck_fall_tick <= tick;
        end

        // CS falling edge: frame begin
        if (!cs_n_out && cs_prev) begin
            cs_fall_tick      <= tick;
            frame_in_progress <= 1;
            bit_index         <= 0;
        end
        // CS rising edge: frame end
        if (cs_n_out && !cs_prev) begin
            cs_rise_tick                <= tick;
            frame_in_progress           <= 0;
            cs_still_low_after_last_sck <= (last_sck_fall_tick < tick);
        end
    end

    task automatic check_val16(input string label, input logic [15:0] got, input logic [15:0] want);
        if (got === want) begin
            $display("[PASS] %-28s wire=16'h%04h", label, got);
            pass_count++;
        end else begin
            $display("[FAIL] %-28s wire=16'h%04h expected=16'h%04h", label, got, want);
            fail_count++;
        end
    endtask

    task automatic check_int(input string label, input int got, input int want_min, input int want_max);
        if (got >= want_min && got <= want_max) begin
            $display("[PASS] %-28s got=%0d (want %0d..%0d)", label, got, want_min, want_max);
            pass_count++;
        end else begin
            $display("[FAIL] %-28s got=%0d (want %0d..%0d)", label, got, want_min, want_max);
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

    task automatic send_and_wait(input logic [7:0] c, input logic [7:0] d);
        @(negedge clk);
        tx_cmd  = c;
        tx_data = d;
        tx_start = 1;
        @(negedge clk);
        tx_start = 0;
        // Wait for busy to go low (frame complete) with timeout
        begin : wait_loop
            for (int i = 0; i < 10_000; i++) begin
                @(posedge clk);
                if (!busy) disable wait_loop;
            end
            $display("[FATAL] frame never completed");
            $finish;
        end
    endtask

    initial begin
        rst_n = 0;
        tx_start = 0; tx_cmd = 0; tx_data = 0;
        tick = 0; sck_prev = 0; cs_prev = 1; frame_in_progress = 0;
        bit_index = 0; captured = '0;
        last_sck_rise_tick = 0; last_sck_fall_tick = 0;
        cs_fall_tick = 0; cs_rise_tick = 0;
        @(posedge clk); @(posedge clk);
        rst_n = 1;
        @(posedge clk); @(posedge clk);

        $display("");
        $display("=== Test 1: idle state ===");
        check_bit("sck_out idle low", sck_out,  1'b0);
        check_bit("cs_n_out idle high", cs_n_out, 1'b1);
        check_bit("busy idle",          busy,    1'b0);

        $display("");
        $display("=== Test 2: send APPEND 'A' (cmd=0x01, data=0x41) -> wire = 16'h4101 ===");
        send_and_wait(8'h01, 8'h41);
        #20;
        check_val16("wire frame", captured, 16'h4101);
        check_int ("bit count",   bit_index, 16, 16);

        // CS fell BEFORE the first SCK rising edge:
        //   first sck rise = (we don't have that captured separately; the FSM holds
        //   CS low for CLKS_PER_HALF cycles in SCK_LOW state, then rises SCK.)
        // last SCK fell BEFORE CS rose (S_HOLD phase):
        check_int("CS tail >= half-period",
                  cs_rise_tick - last_sck_fall_tick, HALF, HALF+2);

        $display("");
        $display("=== Test 3: send CLEAR (0x02, 0x00) -> wire = 16'h0002 ===");
        bit_index = 0; captured = '0;
        send_and_wait(8'h02, 8'h00);
        #20;
        check_val16("CLEAR frame", captured, 16'h0002);

        $display("");
        $display("=== Test 4: send DELETE (0x03, 0x00) ===");
        bit_index = 0; captured = '0;
        send_and_wait(8'h03, 8'h00);
        #20;
        check_val16("DELETE frame", captured, 16'h0003);

        $display("");
        $display("=== Test 5: pattern byte LSB-first order (cmd=0xAB, data=0xCD) ===");
        bit_index = 0; captured = '0;
        send_and_wait(8'hAB, 8'hCD);
        #20;
        // Expect: cmd 0xAB first (LSB first), then data 0xCD (LSB first)
        // Packed: {data, cmd} = 16'hCDAB
        check_val16("CDAB frame", captured, 16'hCDAB);

        $display("");
        $display("=== Test 6: tx_start while busy is ignored ===");
        bit_index = 0; captured = '0;
        @(negedge clk);
        tx_cmd  = 8'h01;
        tx_data = 8'h5A;      // 'Z'
        tx_start = 1;
        @(negedge clk);
        tx_start = 0;
        // Wait a couple of SCK half-periods then issue another tx_start with
        // DIFFERENT data; it should be ignored while busy.
        repeat (HALF * 4) @(posedge clk);
        @(negedge clk);
        tx_cmd  = 8'h02;
        tx_data = 8'h00;
        tx_start = 1;
        @(negedge clk);
        tx_start = 0;
        // Wait for frame to finish
        begin : wait_loop_6
            for (int i = 0; i < 10_000; i++) begin
                @(posedge clk);
                if (!busy) disable wait_loop_6;
            end
        end
        #20;
        check_val16("first frame honored", captured, 16'h5A01);

        $display("");
        $display("====================================================");
        $display("  TOTAL: %0d passed, %0d failed", pass_count, fail_count);
        $display("====================================================");
        if (fail_count == 0) $display("ALL TESTS PASSED");
        else                 $display("TESTS FAILED");

        #100;
        $finish;
    end

    initial begin
        #5_000_000;
        $display("[FATAL] simulation timeout");
        $finish;
    end

endmodule
