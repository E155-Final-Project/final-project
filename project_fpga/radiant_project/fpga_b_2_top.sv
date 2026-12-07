// fpga_b_2_top.sv
// FPGA_B_2 top level: receives characters from FPGA_B over SPI and drives
// 2 more 4-digit 14-seg duplex displays (modules C and D).
//
// Author: Haspard Murphy   Created: 2026-12-02   Updated: 2026-12-03
//
// Data path:
//   FPGA_B.spi_master_cascade -> this.spi_slave -> {append, clear, delete}
//       decode -> char_shift -> seg_rom -> scan_fsm -> pins
//
// Commands (same frame format as FPGA_B):
//   0x01 APPEND  (payload = new char at rightmost digit)
//   0x02 CLEAR   (payload ignored)
//   0x03 DELETE  (payload ignored)
//
// FPGA_B_2 keeps its OWN history stack. On append, chars that fall off
// this FPGA's chars[0] (otherwise lost to void) are pushed. On delete,
// the stack pops to fill chars[0]. Independent of FPGA_B's stack.
//
// No DEMO_MODE here: FPGA_B_2 is purely a cascade receiver. Flash FPGA_B
// in DEMO_MODE and its cascade link drives FPGA_B_2.

module fpga_b_2_top (
    input  logic       sck,         // from FPGA_B cascade master
    input  logic       mosi,
    input  logic       cs_n,
    output logic [6:0] seg,
    output logic [7:0] dig_a,       // module C commons
    output logic [7:0] dig_b        // module D commons
);
    // ---------------- Clock (SB_HFOSC, 24 MHz) ----------------
    // Matches FPGA_B's clock rate so cascade SPI timing is symmetric.
    logic clk;
    SB_HFOSC #(.CLKHF_DIV("0b01")) hf_osc (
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

    // ---------------- SPI slave (from FPGA_B cascade) ----------------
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

    // ---------------- Command decode ----------------
    logic       append, clear, delete;
    logic [7:0] char_in;

    assign append  = frame_valid && (spi_cmd == 8'h01);
    assign clear   = frame_valid && (spi_cmd == 8'h02);
    assign delete  = frame_valid && (spi_cmd == 8'h03);
    assign char_in = spi_data;

    // clear wins the one cycle both pulse together
    wire del_eff = delete & ~clear;

    // ---------------- History stack ----------------
    logic [7:0] pop_char;
    logic       pop_valid;
    logic [7:0] undelete_char;

    history_stack #(.DEPTH(64)) u_hist (
        .clk       (clk),
        .rst_n     (rst_n),
        .push      (pop_valid),
        .push_data (pop_char),
        .pop       (del_eff),
        .pop_data  (undelete_char),
        .empty     ()
    );

    // ---------------- Char buffer + glyph ROM ----------------
    logic [2:0]  rd_digit;
    logic [7:0]  rd_char;
    logic [14:0] seg_pattern;

    char_shift u_buf (
        .clk           (clk),
        .rst_n         (rst_n),
        .append        (append),
        .clear         (clear),
        .delete        (del_eff),
        .char_in       (char_in),
        .undelete_char (undelete_char),
        .rd_digit      (rd_digit),
        .rd_char       (rd_char),
        .pop_char      (pop_char),
        .pop_valid     (pop_valid)
    );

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
