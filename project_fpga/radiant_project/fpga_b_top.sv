// fpga_b_top.sv
// FPGA_B top level: SPI link in, 2 x 4-digit 14-seg duplex displays out.
//
// Author: Haspard Murphy   Created: 2026-11-11
//
// Data path:
//   spi_slave -> cmd decode -> char_shift -> seg_rom -> scan_fsm -> pins
//                                  ^                       |
//                                  +------ rd_digit -------+
//
// Pins (26 of 39 on iCE40 UP5K SG48):
//   3 SPI in (sck, mosi, cs_n) + 7 shared segment bus
//   + 16 digit commons (8 per module, one-hot active per scan phase).
//   Pin assignments go in the .pdc.
//
// Clock: SB_HFOSC at 48 MHz (no PLL needed on FPGA_B).
// Reset: 15-cycle power-on reset counter.
//
// DEMO_MODE = 1: ignore SPI and the char_shift buffer; drive one static glyph
// on one digit, blanks everywhere else. Change DEMO_CHAR / DEMO_DIGIT to pick
// which test character goes on which position.

module fpga_b_top #(
    parameter bit        DEMO_MODE  = 1,     // hardcoded for driver bring-up; flip to 0 once SPI is live
    parameter bit [7:0]  DEMO_CHAR  = "8",   // ASCII glyph shown on DEMO_DIGIT
    parameter bit [2:0]  DEMO_DIGIT = 3'd0   // 0..3 = module A DIG1..DIG4, 4..7 = module B DIG1..DIG4
) (
    input  logic       sck,         // from FPGA_A
    input  logic       mosi,
    input  logic       cs_n,
    output logic [6:0] seg,         // shared 7-bit segment bus (both modules)
    output logic [7:0] dig_a,       // module A commons, one-hot
    output logic [7:0] dig_b        // module B commons, one-hot
);
    // ---------------- Clock (SB_HFOSC, 48 MHz) ----------------
    logic clk;
    SB_HFOSC #(.CLKHF_DIV("0b00")) hf_osc (
        .CLKHFPU (1'b1),
        .CLKHFEN (1'b1),
        .CLKHF   (clk)
    );

    // ---------------- Power-on reset ----------------
    logic [3:0] por_cnt = 4'd0;
    logic       rst_n;
    always_ff @(posedge clk) begin
        if (por_cnt != 4'hF) por_cnt <= por_cnt + 1'b1;
    end
    assign rst_n = (por_cnt == 4'hF);

    // ---------------- SPI slave ----------------
    logic [7:0] spi_cmd, spi_data;
    logic       frame_valid;

    spi_slave u_spi (
        .clk         (clk),
        .rst_n       (rst_n),
        .sck         (sck),
        .mosi        (mosi),
        .cs_n        (cs_n),
        .cmd         (spi_cmd),
        .data        (spi_data),
        .frame_valid (frame_valid)
    );

    // ---------------- Command decode / demo mux (debugging) ----------------
    logic       append, clear;
    logic [7:0] char_in;

    generate if (DEMO_MODE) begin : demo
        // Scroll 0-9, A-Z, space (37 glyphs) right-to-left, one per TICK.
        localparam int TICK_CYCLES = 24_000_000;   // ~250 ms at 48 MHz
        localparam int SEQ_LEN     = 37;

        logic [31:0] tick_cnt;
        logic [5:0]  seq_idx;
        logic        tick;
        logic [7:0]  seq_char;

        always_ff @(posedge clk or negedge rst_n) begin
            if (!rst_n) begin
                tick_cnt <= '0;
                seq_idx  <= '0;
            end else if (tick_cnt == TICK_CYCLES-1) begin
                tick_cnt <= '0;
                seq_idx  <= (seq_idx == SEQ_LEN-1) ? 6'd0 : seq_idx + 1'b1;
            end else begin
                tick_cnt <= tick_cnt + 1'b1;
            end
        end
        assign tick = (tick_cnt == TICK_CYCLES-1);

        always_comb begin
            if      (seq_idx < 6'd10) seq_char = 8'h30 + {2'b00, seq_idx};             // '0'..'9'
            else if (seq_idx < 6'd36) seq_char = 8'h41 + {2'b00, (seq_idx - 6'd10)};   // 'A'..'Z'
            else                       seq_char = 8'h20;                                // space
        end

        assign append  = tick;
        assign clear   = 1'b0;
        assign char_in = seq_char;
    end else begin : live
        assign append  = frame_valid && (spi_cmd == 8'h01);
        assign clear   = frame_valid && (spi_cmd == 8'h02);
        assign char_in = spi_data;
    end endgenerate

     // ---------------- Char buffer + glyph ROM ----------------
    logic [2:0]  rd_digit;
    logic [7:0]  rd_char;
    logic [7:0]  rd_char_buf;    // output of the FIFO buffer; bypassed in demo mode
    logic [14:0] seg_pattern;

    char_shift u_buf (
        .clk      (clk),
        .rst_n    (rst_n),
        .append   (append),
        .clear    (clear),
        .char_in  (char_in),
        .rd_digit (rd_digit),
        .rd_char  (rd_char_buf));

    assign rd_char = rd_char_buf;

    seg_rom u_rom (
        .ascii (rd_char),
        .segs  (seg_pattern)
    );

    // ---------------- Scan FSM ----------------
    scan_fsm u_scan (
        .clk         (clk),
        .rst_n       (rst_n),
        .seg_pattern (seg_pattern),
        .digit_idx   (rd_digit),
        .seg_out     (seg),
        .digit_a     (dig_a),
        .digit_b     (dig_b)
    );
    
endmodule