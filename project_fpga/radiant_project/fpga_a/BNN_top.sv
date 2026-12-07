// BNN_top.sv  (yosys/nextpnr-ice40 copy)
// FPGA_A top level: SPI link from the MCU, the BNN, and the SPI link to FPGA_B.
// Only module instances live here.
//
// Changes from project_fpga/src/BNN_top.sv (Lattice Radiant source):
//   - HSOSC renamed to SB_HFOSC (yosys primitive), CLKHF_DIV is a string.

module BNN_top #(parameter BNN_params::bnn_params_t PARAMS = BNN_params::BNN_PARAMS) (
    // MCU link
    input  logic sck,
    input  logic sdi,
    output logic sdo,
    input  logic load,
    input  logic load_weights,      // 1: SPI words go to the weights, 0: to the image
    input  logic final_char,        // 1: this image is a finished character, send it to FPGA_B
    output logic done,

    // FPGA_B link
    output logic cs_n_b,
    output logic sck_b,
    output logic sdo_b
);

    // 12 MHz internal clock
    logic clk;
    SB_HFOSC #(.CLKHF_DIV("0b10")) hf_osc (.CLKHFPU(1'b1), .CLKHFEN(1'b1), .CLKHF(clk));

    // MCU SPI: takes in 64-bit words, sends back the best class and every class count
    logic [63:0] spi_word;
    logic        word_half, blank;
    logic [7:0]  best_class;
    logic [PARAMS.NUM_CLASSES-1:0][9:0] class_counts;

    BNN_spi_mcu #(.PARAMS(PARAMS)) spi_mcu (
        .sck(sck), .sdi(sdi), .load(load), .sdo(sdo), .done(done),
        .word(spi_word), .word_half(word_half), .blank(blank),
        .best_class(best_class), .class_counts(class_counts));

    logic new_word, load_start, load_weights_s, final_char_s, core_reset;

    BNN_sync sync (
        .clk(clk), .word_half(word_half), .load(load), .load_weights(load_weights),
        .final_char(final_char),
        .new_word(new_word), .load_start(load_start), .load_weights_s(load_weights_s),
        .final_char_s(final_char_s), .core_reset(core_reset));

    logic [63:0] activations, weight;
    logic  [9:0] thresh;
    logic  [4:0] word_idx;
    logic  [1:0] layer;
    logic  [9:0] neuron;
    logic [13:0] weight_addr;
    logic        act_bit, act_we;

    memory #(.PARAMS(PARAMS)) mem (
        .clk(clk),
        .new_word(new_word), .load_start(load_start), .load_weights(load_weights_s), .load_data(spi_word),
        .weight_addr(weight_addr), .layer(layer), .word(word_idx), .neuron(neuron),
        .act_bit(act_bit), .act_we(act_we),
        .weight(weight), .thresh(thresh), .activations(activations));

    BNN_core #(.PARAMS(PARAMS)) core (
        .clk(clk), .reset(core_reset), .done(done),
        .data_in(activations), .weight(weight), .thresh(thresh),
        .word(word_idx), .layer(layer), .neuron(neuron),
        .weight_addr(weight_addr), .best_class(best_class),
        .act_bit(act_bit), .act_we(act_we), .class_counts(class_counts));

    BNN_spi_b spi_b (
        .clk(clk), .reset(core_reset), .done(done), .send(final_char_s & ~blank),
        .best_class(best_class), .cs_n(cs_n_b), .sck(sck_b), .sdo(sdo_b));

endmodule
