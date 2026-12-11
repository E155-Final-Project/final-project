// char_shift_tb.sv
// Self-checking testbench for char_shift.sv.
// Verifies:
//   - Reset state: all 8 entries are ASCII space (0x20)
//   - APPEND: chars[7] <= char_in, chars[0..6] shift left (chars[i]<=chars[i+1])
//             pop_char = old chars[0], pop_valid pulses
//   - DELETE: chars[0] <= undelete_char, chars[1..7] shift right (chars[i]<=chars[i-1])
//             pop_valid stays low
//   - CLEAR : all 8 entries become 0x20, pop_valid stays low
//   - Priority on same cycle: CLEAR > DELETE > APPEND
//
// Run:
//   iverilog -g2012 -o /tmp/char_shift_tb radiant_project/char_shift.sv sim/char_shift_tb.sv
//   vvp /tmp/char_shift_tb

`timescale 1ns/1ps

module char_shift_tb;

    // ---------------- DUT I/O ----------------
    logic       clk, rst_n;
    logic       append, clear, delete;
    logic [7:0] char_in, undelete_char;
    logic [2:0] rd_digit;
    logic [7:0] rd_char, pop_char;
    logic       pop_valid;

    char_shift dut (.*);

    // ---------------- 100 MHz test clock ----------------
    initial clk = 0;
    always #5 clk = ~clk;

    // ---------------- Scorekeeping ----------------
    int pass_count = 0;
    int fail_count = 0;

    // Sample a digit through the rd_digit port, synchronously.
    task automatic read_digit(input int d, output logic [7:0] c);
        rd_digit = d[2:0];
        @(posedge clk); #1;
        c = rd_char;
    endtask

    // Verify every one of chars[0..7] via the read port. Expected is a 64-bit
    // packed vector, byte i (chars[i]) in bits [8*i+7 : 8*i].
    task automatic check_all(input string label, input logic [63:0] expected);
        logic [7:0] got, want;
        bit any_fail = 0;
        string msg = "";
        for (int i = 0; i < 8; i++) begin
            read_digit(i, got);
            want = expected[8*i +: 8];
            if (got !== want) begin
                any_fail = 1;
                $sformat(msg, "%s chars[%0d]=%02h(exp %02h) ", msg, i, got, want);
            end
        end
        if (any_fail) begin
            $display("[FAIL] %-24s %s", label, msg);
            fail_count++;
        end else begin
            $display("[PASS] %-24s chars = \"%c%c%c%c%c%c%c%c\"",
                     label,
                     expected[7:0],   expected[15:8], expected[23:16], expected[31:24],
                     expected[39:32], expected[47:40], expected[55:48], expected[63:56]);
            pass_count++;
        end
    endtask

    // Build the 64-bit expected vector from 8 byte literals (low byte = chars[0]).
    function automatic logic [63:0] c8(input logic [7:0] b0, b1, b2, b3, b4, b5, b6, b7);
        return {b7, b6, b5, b4, b3, b2, b1, b0};
    endfunction

    task automatic check_signal(input string label, input logic got, input logic want);
        if (got === want) begin
            $display("[PASS] %-24s %s=%0b", label, "signal", got);
            pass_count++;
        end else begin
            $display("[FAIL] %-24s %s=%0b (expected %0b)", label, "signal", got, want);
            fail_count++;
        end
    endtask

    task automatic check_val(input string label, input logic [7:0] got, input logic [7:0] want);
        if (got === want) begin
            $display("[PASS] %-24s got=%02h", label, got);
            pass_count++;
        end else begin
            $display("[FAIL] %-24s got=%02h (expected %02h)", label, got, want);
            fail_count++;
        end
    endtask

    // Pulse a one-cycle control (append/clear/delete).
    task automatic pulse_append(input logic [7:0] c);
        @(negedge clk);
        append = 1; char_in = c;
        @(negedge clk);
        append = 0; char_in = 8'h00;
    endtask

    task automatic pulse_delete(input logic [7:0] under);
        @(negedge clk);
        delete = 1; undelete_char = under;
        @(negedge clk);
        delete = 0; undelete_char = 8'h00;
    endtask

    task automatic pulse_clear;
        @(negedge clk);
        clear = 1;
        @(negedge clk);
        clear = 0;
    endtask

    // ---------------- Main ----------------
    initial begin
        rst_n = 0;
        append = 0; clear = 0; delete = 0;
        char_in = 0; undelete_char = 0; rd_digit = 0;

        @(posedge clk); @(posedge clk);
        rst_n = 1;
        @(posedge clk); @(posedge clk);

        $display("");
        $display("=== Test 1: reset state is all spaces ===");
        check_all("reset",
            c8(" ", " ", " ", " ", " ", " ", " ", " "));

        $display("");
        $display("=== Test 2: single APPEND '7' lands in chars[7] ===");
        pulse_append("7");
        check_all("append '7'",
            c8(" ", " ", " ", " ", " ", " ", " ", "7"));
        // chars[0] was ' ', so pop_char should carry ' ', but pop_valid
        // only pulses ON the append cycle itself; here we check the shifted state.

        $display("");
        $display("=== Test 3: four APPENDs roll the log ===");
        pulse_append("0");
        pulse_append("1");
        pulse_append("A");
        pulse_append("B");
        // After: shift left 4 times, newest at chars[7]
        // chars = ' ',' ',' ',' ','7','0','1','A','B' -- wait, only 8 entries
        // After APPEND '0': [sp,sp,sp,sp,sp,sp,'7','0']
        // After APPEND '1': [sp,sp,sp,sp,sp,'7','0','1']
        // After APPEND 'A': [sp,sp,sp,sp,'7','0','1','A']
        // After APPEND 'B': [sp,sp,sp,'7','0','1','A','B']
        check_all("4 appends",
            c8(" ", " ", " ", "7", "0", "1", "A", "B"));

        $display("");
        $display("=== Test 4: CLEAR blanks every entry ===");
        pulse_clear();
        check_all("clear",
            c8(" ", " ", " ", " ", " ", " ", " ", " "));

        $display("");
        $display("=== Test 5: APPEND -> pop_char/pop_valid semantics ===");
        // Prime chars[0..7] = '1'..'8' by 8 appends.
        pulse_append("1"); pulse_append("2"); pulse_append("3"); pulse_append("4");
        pulse_append("5"); pulse_append("6"); pulse_append("7"); pulse_append("8");
        check_all("fill 1..8",
            c8("1", "2", "3", "4", "5", "6", "7", "8"));

        // Now watch pop_char on the next APPEND ('9'): chars[0]='1' must drop off.
        // pop_char and pop_valid are combinational, so sample them BEFORE the
        // clock edge that performs the shift (while chars[0] still holds '1').
        @(negedge clk);
        append = 1; char_in = "9";
        #1;
        check_signal("pop_valid on append", pop_valid, 1'b1);
        check_val   ("pop_char on append",  pop_char,  "1");
        @(posedge clk);
        @(negedge clk);
        append = 0;
        #1;
        check_signal("pop_valid clears", pop_valid, 1'b0);
        check_all("after append '9'",
            c8("2", "3", "4", "5", "6", "7", "8", "9"));

        $display("");
        $display("=== Test 6: DELETE pulls undelete_char into chars[0] ===");
        pulse_delete("Z");
        // chars shift right, chars[0] <= 'Z'
        // Before: '2','3','4','5','6','7','8','9'
        // After : 'Z','2','3','4','5','6','7','8'  (old chars[7]='9' falls off)
        check_all("delete, undelete='Z'",
            c8("Z", "2", "3", "4", "5", "6", "7", "8"));

        $display("");
        $display("=== Test 7: DELETE does NOT pulse pop_valid ===");
        @(negedge clk);
        delete = 1; undelete_char = "Y";
        @(posedge clk); #1;
        check_signal("pop_valid on delete", pop_valid, 1'b0);
        @(negedge clk);
        delete = 0; undelete_char = 0;
        @(posedge clk);

        $display("");
        $display("=== Test 8: priority -- CLEAR beats DELETE and APPEND ===");
        // Prime something non-blank.
        pulse_append("X");
        @(negedge clk);
        clear = 1; delete = 1; append = 1;
        char_in = "Q"; undelete_char = "W";
        @(posedge clk); #1;
        check_signal("clear-wins -> no pop",  pop_valid, 1'b0);
        @(negedge clk);
        clear = 0; delete = 0; append = 0;
        @(posedge clk);
        check_all("clear-wins state",
            c8(" ", " ", " ", " ", " ", " ", " ", " "));

        $display("");
        $display("=== Test 9: priority -- DELETE beats APPEND (both w/o clear) ===");
        pulse_append("K");
        @(negedge clk);
        delete = 1; append = 1;
        char_in = "N"; undelete_char = "M";
        @(posedge clk); #1;
        check_signal("delete-wins -> no pop", pop_valid, 1'b0);
        @(negedge clk);
        delete = 0; append = 0;
        @(posedge clk);
        // Before conflict: last state after pulse_append("K") was
        //   [sp,sp,sp,sp,sp,sp,sp,'K'].
        // DELETE wins: everything shifts right by 1, chars[0]<='M', chars[7] falls off.
        check_all("delete-wins state",
            c8("M", " ", " ", " ", " ", " ", " ", " "));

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
        #1_000_000;
        $display("[FATAL] simulation timeout");
        $finish;
    end

endmodule
