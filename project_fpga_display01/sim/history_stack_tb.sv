// history_stack_tb.sv
// Self-checking testbench for history_stack.sv.
// Covers:
//   - Reset: empty=1, pop_data=0x20
//   - Single push -> empty clears; pop returns that byte
//   - LIFO ordering over many pushes
//   - Pop-from-empty: pop_data == 0x20, stack stays empty
//   - Wrap-around when more than DEPTH chars pushed (oldest gets overwritten)
//   - simultaneous push+pop (caller promises mutex, but DUT must not move pointers)
//
// Run (small DEPTH for fast sim):
//   iverilog -g2012 -o /tmp/hs_tb radiant_project/history_stack.sv sim/history_stack_tb.sv
//   vvp /tmp/hs_tb

`timescale 1ns/1ps

module history_stack_tb;

    localparam int DEPTH = 8;        // small, so wrap tests run quickly

    logic       clk, rst_n;
    logic       push, pop;
    logic [7:0] push_data;
    logic [7:0] pop_data;
    logic       empty;

    history_stack #(.DEPTH(DEPTH)) dut (.*);

    initial clk = 0;
    always #5 clk = ~clk;

    int pass_count = 0;
    int fail_count = 0;

    task automatic check_val(input string label, input logic [7:0] got, input logic [7:0] want);
        if (got === want) begin
            $display("[PASS] %-28s got=%02h (%s)", label, got, want == 8'h20 ? "SP" : "chr");
            pass_count++;
        end else begin
            $display("[FAIL] %-28s got=%02h expected=%02h", label, got, want);
            fail_count++;
        end
    endtask

    task automatic check_bit(input string label, input logic got, input logic want);
        if (got === want) begin
            $display("[PASS] %-28s empty=%0b", label, got);
            pass_count++;
        end else begin
            $display("[FAIL] %-28s empty=%0b (expected %0b)", label, got, want);
            fail_count++;
        end
    endtask

    task automatic do_push(input logic [7:0] b);
        @(negedge clk);
        push = 1; pop = 0; push_data = b;
        @(negedge clk);
        push = 0; push_data = 0;
    endtask

    task automatic do_pop;
        @(negedge clk);
        push = 0; pop = 1;
        @(negedge clk);
        pop = 0;
    endtask

    initial begin
        rst_n = 0;
        push = 0; pop = 0; push_data = 0;
        @(posedge clk); @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        $display("");
        $display("=== Test 1: reset ===");
        check_bit("reset empty",  empty,    1'b1);
        check_val("reset pop_data", pop_data, 8'h20);

        $display("");
        $display("=== Test 2: single push then pop (LIFO identity) ===");
        do_push("K");
        check_bit("after push empty",   empty, 1'b0);
        check_val("after push pop_data",pop_data, "K");
        do_pop();
        check_bit("after pop empty",    empty, 1'b1);
        check_val("after pop pop_data", pop_data, 8'h20);

        $display("");
        $display("=== Test 3: LIFO ordering over DEPTH-1 pushes ===");
        do_push("A");
        do_push("B");
        do_push("C");
        do_push("D");       // stack bottom->top: A B C D
        check_val("top is D",   pop_data, "D");
        do_pop();
        check_val("top is C",   pop_data, "C");
        do_pop();
        check_val("top is B",   pop_data, "B");
        do_pop();
        check_val("top is A",   pop_data, "A");
        do_pop();
        check_bit("empty after 4 pops", empty, 1'b1);

        $display("");
        $display("=== Test 4: pop-from-empty leaves state unchanged ===");
        do_pop();
        check_bit("still empty after pop", empty, 1'b1);
        check_val("sentinel pop_data",     pop_data, 8'h20);
        do_push("Z");
        check_val("push after empty-pop",  pop_data, "Z");
        do_pop();
        check_bit("empty again",            empty, 1'b1);

        $display("");
        $display("=== Test 5: wrap-around (push DEPTH+2 items, oldest overwritten) ===");
        // DEPTH = 8, push 10 items: '1'..'9',':'. Oldest two ('1','2') fall off.
        do_push("1"); do_push("2"); do_push("3"); do_push("4"); do_push("5");
        do_push("6"); do_push("7"); do_push("8"); do_push("9"); do_push(":");
        // LIFO top should now be ':'. Popping 8 times should return:
        //   :, 9, 8, 7, 6, 5, 4, 3   (then empty)
        check_val("top is ':'",   pop_data, ":");
        do_pop(); check_val("pop 2", pop_data, "9");
        do_pop(); check_val("pop 3", pop_data, "8");
        do_pop(); check_val("pop 4", pop_data, "7");
        do_pop(); check_val("pop 5", pop_data, "6");
        do_pop(); check_val("pop 6", pop_data, "5");
        do_pop(); check_val("pop 7", pop_data, "4");
        do_pop(); check_val("pop 8", pop_data, "3");
        do_pop();
        check_bit("empty after draining 8", empty, 1'b1);

        $display("");
        $display("=== Test 6: simultaneous push+pop is a no-op ===");
        // Prime with one item
        do_push("P");
        @(negedge clk);
        push = 1; pop = 1; push_data = "X";
        @(negedge clk);
        push = 0; pop = 0; push_data = 0;
        @(posedge clk); #1;
        // DUT contract: simultaneous push+pop is caller's problem; verify
        // the DUT doesn't crash and that pop_data still reads a sensible value.
        // It should still show 'P' (no movement).
        check_val("push+pop no-op top",  pop_data, "P");
        check_bit("push+pop no-op empty", empty, 1'b0);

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
