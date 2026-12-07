// BNN_spi_mcu.sv
// SPI slave for the MCU (mode 0, LSB first), clocked by sck.
// While load is high, every 64 bits in make one word. After done, the MCU reads
// 60 bytes: the best class, then 47 10-bit counts. A blank image reads all 1s.

module BNN_spi_mcu #(parameter BNN_params::bnn_params_t PARAMS = BNN_params::BNN_PARAMS) (
    input  logic        sck,
    input  logic        sdi,
    input  logic        load,
    output logic        sdo,
    input  logic        done,
    output logic [63:0] word,           // last finished 64-bit word
    output logic        word_half,      // high for bits 32-63 of a word, falls when word updates
    output logic        blank,          // the last image had no ink
    input  logic [7:0]  best_class,
    input  logic [PARAMS.NUM_CLASSES-1:0][9:0] class_counts
);

    localparam int RESULT_BITS = PARAMS.NUM_CLASSES * 10 + 8;

    logic [5:0]  bitcnt;
    logic [63:0] shreg;
    logic        sdo_delayed, was_done;
    logic [RESULT_BITS-1:0] result;     // {class counts, best class}
    logic        started, ink;          // ink: the frame had at least one 1 bit

    // count bits while load is high, wraps every 64
    always_ff @(posedge sck or negedge load)
        if (!load) bitcnt <= 0;
        else       bitcnt <= bitcnt + 6'd1;

    // shift in at the top, so after 64 bits the first bit is in bit 0
    always_ff @(posedge sck) begin
        shreg <= {sdi, shreg[63:1]};
        if (load && bitcnt == 6'd63) word <= {sdi, shreg[63:1]};
    end

    assign word_half = bitcnt[5];

    // blank frame check
    always_ff @(posedge sck or negedge load)
        if (!load) started <= 1'b0;
        else       started <= 1'b1;

    always_ff @(posedge sck)
        if (load) ink <= (started & ink) | sdi;

    assign blank = ~ink;

    // capture the result before done, then shift it out
    always_ff @(posedge sck)
        if (!was_done) result <= ink ? {class_counts, best_class} : '1;
        else           result <= {1'b0, result[RESULT_BITS-1:1]};

    // sdo changes on the falling edge of sck
    always_ff @(negedge sck) begin
        was_done    <= done;
        sdo_delayed <= result[1];
    end

    // the first bit has to be on sdo before the first rising edge
    assign sdo = (done & !was_done) ? (best_class[0] | ~ink) : sdo_delayed;

endmodule
