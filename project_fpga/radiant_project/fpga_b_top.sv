// fpga_b_top.sv
// FPGA_B top level: SPI link in from FPGA_A, 2 x 4-digit 14-seg duplex
// displays out, delete pushbutton in, SPI cascade link out to FPGA_B_2.
//
// Author: Haspard Murphy   Created: 2026-11-11   Updated: 2026-12-03
//
// Data path:
//   spi_slave -> cmd decode -> char_shift -> seg_rom -> scan_fsm -> pins
//                                 ^                       |
//                                 +------ rd_digit -------+
//
//   On append: chars[0] leaves char_shift and is BOTH
//     - pushed onto history_stack (for future delete-undo), AND
//     - cascaded to FPGA_B_2 via spi_master_cascade (cmd 0x01).
//
//   On delete (debounced button press):
//     - history_stack pops; its top feeds char_shift.undelete_char,
//     - char_shift shifts right so chars[0] <= undelete_char,
//     - spi_master_cascade sends cmd 0x03 to FPGA_B_2.
//
// Clock: SB_HFOSC at 48 MHz. Reset: 15-cycle power-on counter.
//
// DEMO_MODE = 1: scroll 0-9, A-Z into char_shift at ~250 ms per step,
// instead of using SPI from FPGA_A. Delete button and cascade still work
// in DEMO_MODE, so pressing the button during the scroll pulls old chars
// back from history and the whole 16-char ticker (FPGA_B_2 included)
// slides right.

module fpga_b_top #(
    parameter bit DEMO_MODE = 0
) (
    input  logic       sck,         // from FPGA_A
    input  logic       mosi,
    input  logic       cs_n,
    input  logic       btn_del,     // delete pushbutton, active-low
    input  logic       btn_space,   // space pushbutton, active-low
    output logic [6:0] seg,
    output logic [7:0] dig_a,
    output logic [7:0] dig_b,
    output logic       sck_out,     // cascade to FPGA_B_2
    output logic       mosi_out,
    output logic       cs_n_out,
    output logic       lat_probe
);
    // ---------------- Clock (SB_HFOSC, 24 MHz) ----------------
    // Dropped from 48 MHz: nextpnr fmax hit ~33 MHz with the 64-entry
    // history_stack read mux. 24 MHz leaves >40% margin and keeps all
    // downstream timers (scan refresh, debouncer, cascade SCK) in spec.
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

    // ---------------- SPI slave (from FPGA_A) ----------------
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

    // ---------------- Command decode / demo mux ----------------
    logic       append, clear;
    logic [7:0] char_in;

    generate if (DEMO_MODE) begin : demo
        localparam int TICK_CYCLES = 12_000_000;    // ~500 ms at 24 MHz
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
            if      (seq_idx < 6'd10) seq_char = 8'h30 + {2'b00, seq_idx};
            else if (seq_idx < 6'd36) seq_char = 8'h41 + {2'b00, (seq_idx - 6'd10)};
            else                      seq_char = 8'h20;
        end

        assign append  = tick;
        assign clear   = 1'b0;
        assign char_in = seq_char;
    end else begin : live
        assign append  = frame_valid && (spi_cmd == 8'h01);
        assign clear   = frame_valid && (spi_cmd == 8'h02);
        assign char_in = spi_data;
    end endgenerate

    // ---------------- Delete button ----------------
    logic del_pulse;

    debouncer u_deb (
        .clk         (clk),
        .rst_n       (rst_n),
        .btn_n       (btn_del),
        .press_pulse (del_pulse)
    );
    
    // clear wins over delete the one cycle both pulse together
    wire del_eff = del_pulse & ~clear;

    // ---------------- space button ----------------
    logic space_pulse;

    debouncer u_deb_space (
        .clk         (clk),
        .rst_n       (rst_n),
        .btn_n       (btn_space),
        .press_pulse (space_pulse)
    );

    // Space button fires an APPEDN of ASCII 0x20
    wire append_eff = append | space_pulse;
    wire [7:0] char_eff = append ? char_in : 8'h20;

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
        .append        (append_eff),
        .clear         (clear),
        .delete        (del_eff),
        .char_in       (char_eff),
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

    // Latency probe: when a classified char lands in chars[7], pulse lat_probe
    // high for 2^16 / 24 MHz ≈ 2.73 ms so it's visible at 1 ms/div on the scope.

    logic [15:0] probe_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) probe_cnt <= 16'd0;
        else if (append) probe_cnt <= 16'hFFFF;
        else if (|probe_cnt) probe_cnt <= probe_cnt - 16'd1;
    end
    assign lat_probe = |probe_cnt;

    // ---------------- SPI cascade master to FPGA_B_2 ----------------
    // pop_valid and del_eff cannot co-pulse (enforced inside char_shift),
    // so a 2:1 mux on cmd/data is safe.
    wire        casc_start = pop_valid | del_eff;
    wire [7:0]  casc_cmd   = del_eff ? 8'h03 : 8'h01;
    wire [7:0]  casc_data  = del_eff ? 8'h00 : pop_char;

    spi_master_cascade u_casc (
        .clk       (clk),
        .rst_n     (rst_n),
        .tx_start  (casc_start),
        .tx_cmd    (casc_cmd),
        .tx_data   (casc_data),
        .sck_out   (sck_out),
        .mosi_out  (mosi_out),
        .cs_n_out  (cs_n_out),
        .busy      ()
    );

endmodule
