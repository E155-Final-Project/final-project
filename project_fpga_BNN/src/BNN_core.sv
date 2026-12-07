// BNN_core.sv
// Runs the network one 64-bit word per clock: XNOR, popcount, threshold.
// The output layer keeps every class's count and the index of the largest.

module BNN_core #(parameter BNN_params::bnn_params_t PARAMS = BNN_params::BNN_PARAMS) (
    input  logic        clk,
    input  logic        reset,
    output logic        done,

    input  logic [63:0] data_in,
    input  logic [63:0] weight,
    input  logic [9:0]  thresh,
    output logic [4:0]  word,
    output logic [1:0]  layer,
    output logic [9:0]  neuron,
    output logic [13:0] weight_addr,
    output logic [7:0]  best_class,
    output logic        act_bit,
    output logic        act_we,
    output logic [PARAMS.NUM_CLASSES-1:0][9:0] class_counts    // class 0 in [0]
);

    // XNOR and popcount
    logic [63:0] data_xnor;
    logic [6:0]  pop;
    assign data_xnor = ~(data_in ^ weight);

    popcount popcount1 (.data_in(data_xnor), .count_out(pop));

    // where we are in the network
    localparam logic [0:PARAMS.N_LAYERS-1][4:0] N_WORDS =
        '{PARAMS.L0_WORDS, PARAMS.L1_WORDS, PARAMS.L2_WORDS, PARAMS.L3_WORDS};
    localparam logic [0:PARAMS.N_LAYERS-1][9:0] N_NEURONS =
        '{PARAMS.L0_NEURONS, PARAMS.L1_NEURONS, PARAMS.L2_NEURONS, PARAMS.L3_NEURONS};

    logic last_word, last_neuron, last_layer;
    assign last_word   = (word == N_WORDS[layer]);
    assign last_neuron = (neuron == N_NEURONS[layer] - 1);
    assign last_layer  = (layer == PARAMS.N_LAYERS - 1);

    // running popcount sum for this neuron
    logic [9:0] sum, sum_next, best;
    assign sum_next = sum + pop;
    assign act_bit  = (sum_next >= thresh);         // only valid on the last word
    assign act_we   = last_word & ~last_layer & ~done;

    always_ff @(posedge clk) begin
        if (reset) begin
            word        <= 0;
            weight_addr <= 0;
            neuron      <= 0;
            layer       <= 0;
            sum         <= 0;
            best        <= 0;
            best_class  <= 0;
            done        <= 0;
        end
        else if (!done) begin
            if (!last_word) begin
                word        <= word + 5'd1;
                weight_addr <= weight_addr + 14'd1;
                if (word != 0) sum <= sum_next;     // data for word-1 arrives now
            end
            else begin                              // end of a neuron
                word <= 0;
                sum  <= 0;
                if (last_layer) begin
                    class_counts <= {sum_next, class_counts[PARAMS.NUM_CLASSES-1:1]};
                    if (sum_next > best) begin
                        best       <= sum_next;
                        best_class <= neuron[7:0];
                    end
                end
                if (!last_neuron)
                    neuron <= neuron + 10'd1;
                else begin                          // end of a layer
                    neuron <= 0;
                    if (last_layer) done  <= 1;
                    else            layer <= layer + 2'd1;
                end
            end
        end
    end

endmodule
