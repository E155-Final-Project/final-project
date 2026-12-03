`timescale 1ns/1ps

// memory testbench.
// 1. Writes l0..l3_weights.mem into the SPRAM through the load port.
// 2. Reads every weight word back (one-clock latency) and compares.
// 3. Reads every threshold for layers 0..2 and checks that layer 3 gives 0.
//
// Reads the .mem files from +MEM_DIR (default ../../BNN/mem, for running from
// project_fpga/sim like the other testbenches). The testbench loads the
// threshold ROMs itself, since BNN_thresh's paths are set for Radiant.
// Needs the Radiant iCE40UP simulation library for SP256K.

module memory_tb;

    import BNN_params::*;
    localparam bnn_params_t P = BNN_PARAMS;

    localparam int L0_BASE = 0;
    localparam int L1_BASE = L0_BASE + P.L0_NEURONS * P.L0_WORDS;   // 6656
    localparam int L2_BASE = L1_BASE + P.L1_NEURONS * P.L1_WORDS;   // 10752
    localparam int L3_BASE = L2_BASE + P.L2_NEURONS * P.L2_WORDS;   // 14848
    localparam int N_WEIGHT_WORDS = L3_BASE + P.L3_NEURONS * P.L3_WORDS;  // 15224

    logic        clk = 0;
    logic        new_word, load_start, load_weights;
    logic [63:0] load_data;
    logic [13:0] weight_addr;
    logic [1:0]  layer;
    logic [9:0]  neuron;
    logic [63:0] weight;
    logic [9:0]  thresh;
    logic [4:0]  word = 0;                 // activation port unused here
    logic        act_bit = 0, act_we = 0;
    logic [63:0] activations;

    memory dut (.*);

    always #10 clk = ~clk;

    logic [63:0] w_exp [0:N_WEIGHT_WORDS-1];
    logic [9:0]  t0 [0:511], t1 [0:511], t2 [0:511];

    function automatic logic [9:0] t_exp(int l, int n);
        case (l)
            0:       return t0[n];
            1:       return t1[n];
            2:       return t2[n];
            default: return 10'd0;   // output layer has no threshold
        endcase
    endfunction

    int errors = 0;
    string mem_dir;

    initial begin
        if (!$value$plusargs("MEM_DIR=%s", mem_dir)) mem_dir = "../../BNN/mem";

        $readmemh({mem_dir, "/l0_weights.mem"}, w_exp, L0_BASE, L1_BASE - 1);
        $readmemh({mem_dir, "/l1_weights.mem"}, w_exp, L1_BASE, L2_BASE - 1);
        $readmemh({mem_dir, "/l2_weights.mem"}, w_exp, L2_BASE, L3_BASE - 1);
        $readmemh({mem_dir, "/l3_weights.mem"}, w_exp, L3_BASE, N_WEIGHT_WORDS - 1);
        $readmemh({mem_dir, "/l0_thresh.mem"},  t0);
        $readmemh({mem_dir, "/l1_thresh.mem"},  t1);
        $readmemh({mem_dir, "/l2_thresh.mem"},  t2);
        $readmemh({mem_dir, "/l0_thresh.mem"},  dut.thresh_rom.l0_thresh_rom.mem);
        $readmemh({mem_dir, "/l1_thresh.mem"},  dut.thresh_rom.l1_thresh_rom.mem);
        $readmemh({mem_dir, "/l2_thresh.mem"},  dut.thresh_rom.l2_thresh_rom.mem);

        new_word = 0; load_start = 0; load_weights = 0; load_data = 0;
        weight_addr = 0; layer = 0; neuron = 0;
        @(negedge clk);

        // 1. load: load_start resets the address, then one new_word per word
        load_weights = 1;
        load_start = 1;
        @(negedge clk);
        load_start = 0;
        for (int a = 0; a < N_WEIGHT_WORDS; a++) begin
            new_word = 1; load_data = w_exp[a];
            @(negedge clk);
        end
        new_word = 0;
        load_weights = 0;
        @(negedge clk);

        // 2. weight read-back: address set at a negedge, data valid after the next posedge
        for (int a = 0; a < N_WEIGHT_WORDS; a++) begin
            weight_addr = a;
            @(negedge clk);
            if (weight !== w_exp[a]) begin
                if (errors < 10)
                    $display("weight[%0d] = %h, expected %h", a, weight, w_exp[a]);
                errors++;
            end
        end

        // 3. thresholds
        for (int l = 0; l < P.N_LAYERS; l++) begin
            for (int n = 0; n < 512; n++) begin
                layer = l; neuron = n;
                @(negedge clk);
                if (thresh !== t_exp(l, n)) begin
                    if (errors < 10)
                        $display("thresh[L%0d][%0d] = %0d, expected %0d",
                                 l, n, thresh, t_exp(l, n));
                    errors++;
                end
            end
        end

        if (errors == 0) $display("PASS: %0d weight words, %0d thresholds", N_WEIGHT_WORDS, 3*512);
        else             $display("FAIL: %0d mismatches", errors);
        $stop;
    end

endmodule
