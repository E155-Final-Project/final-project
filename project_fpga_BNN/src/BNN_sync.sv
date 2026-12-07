// BNN_sync.sv
// Brings the MCU pins and the SPI word handshake into the 12 MHz clock domain.
// Sequential: 2-flop synchronizers plus edge detects, no reset needed.

module BNN_sync (
    input  logic clk,
    input  logic word_half,         // from BNN_spi_mcu (sck domain), falls when a word is ready
    input  logic load,              // MCU pins, asynchronous
    input  logic load_weights,
    input  logic final_char,

    output logic new_word,          // one clk pulse per finished 64-bit word
    output logic load_start,        // one clk pulse when load rises
    output logic load_weights_s,
    output logic final_char_s,
    output logic core_reset         // holds the core while the MCU is loading
);

    logic [2:0] half_sync, load_sync;
    logic [1:0] load_weights_sync, final_char_sync;

    always_ff @(posedge clk) begin
        half_sync         <= {half_sync[1:0], word_half};
        load_sync         <= {load_sync[1:0], load};
        load_weights_sync <= {load_weights_sync[0], load_weights};
        final_char_sync   <= {final_char_sync[0], final_char};
    end

    assign new_word       = half_sync[2] & ~half_sync[1];
    assign load_start     = load_sync[1] & ~load_sync[2];
    assign load_weights_s = load_weights_sync[1];
    assign final_char_s   = final_char_sync[1];
    assign core_reset     = load_sync[1] | load_weights_sync[1];

endmodule
