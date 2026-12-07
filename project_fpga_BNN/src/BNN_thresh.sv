// BNN_thresh.sv
// Hidden-layer thresholds, one EBR ROM per layer. Registered read: thresh is
// valid one clock after neuron changes.

module BNN_thresh (
    input  logic       clk,
    input  logic [1:0] layer,
    input  logic [8:0] neuron,
    output logic [9:0] thresh
);

    // Paths are relative to radiant_project/final_project/impl_1.
    // The .mem files are 12 bits wide, but every threshold fits in 10.
    logic [11:0] l0_rom [0:511];
    logic [11:0] l1_rom [0:511];
    logic [11:0] l2_rom [0:511];

    initial begin
        $readmemh("../../BNN/mem/l0_thresh.mem", l0_rom);
        $readmemh("../../BNN/mem/l1_thresh.mem", l1_rom);
        $readmemh("../../BNN/mem/l2_thresh.mem", l2_rom);
    end

    logic [11:0] l0_thresh, l1_thresh, l2_thresh;
    always_ff @(posedge clk) begin
        l0_thresh <= l0_rom[neuron];
        l1_thresh <= l1_rom[neuron];
        l2_thresh <= l2_rom[neuron];
    end

    always_comb
        case (layer)
            2'd0:    thresh = l0_thresh[9:0];
            2'd1:    thresh = l1_thresh[9:0];
            2'd2:    thresh = l2_thresh[9:0];
            default: thresh = '0;    // output layer uses argmax, not a threshold
        endcase

endmodule
