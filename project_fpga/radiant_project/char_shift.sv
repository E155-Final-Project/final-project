// char_shift.sv
// FPGA_B / FPGA_B_2: 8-character rolling log shown on the 2x 4-digit 14-seg bank.
//
// Author: Haspard Murphy   Created: 2026-11-11   Updated: 2026-12-03
//
// Behavior:
//   - append : newest char enters at chars[7]; everything shifts one place
//              toward chars[0]; chars[0]'s old value drops off. That dropped
//              value is exposed on pop_char with pop_valid pulsing, so a
//              cascade link downstream can carry it to the next FPGA.
//   - delete : chars[7]'s content is discarded; everything shifts one place
//              toward chars[7]; chars[0] takes undelete_char from the
//              caller's history stack. Mirror of append.
//   - clear  : all 8 entries become ASCII space (8'h20).
//   - Reset  : same as clear.
//
// Priority if multiple pulses arrive the same cycle: clear > delete > append.
// pop_valid is suppressed when clear or delete would win, so a downstream
// cascade only sees real pop events.

module char_shift (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       append,          // 1-cycle pulse: add char_in at right
    input  logic       clear,           // 1-cycle pulse: blank the log
    input  logic       delete,          // 1-cycle pulse: undo most-recent
    input  logic [7:0] char_in,         // ASCII, used on append
    input  logic [7:0] undelete_char,   // ASCII, used on delete to fill chars[0]
    input  logic [2:0] rd_digit,        // from scan_fsm
    output logic [7:0] rd_char,         // ASCII for the lit digit
    output logic [7:0] pop_char,        // value about to leave chars[0] on append
    output logic       pop_valid        // pulse: an append actually shifted
);

    logic [7:0] chars [7:0];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < 8; i++) chars[i] <= 8'h20;
        end
        else if (clear) begin
            for (int i = 0; i < 8; i++) chars[i] <= 8'h20;
        end
        else if (delete) begin
            for (int i = 7; i > 0; i--) chars[i] <= chars[i-1];
            chars[0] <= undelete_char;
        end
        else if (append) begin
            for (int i = 0; i < 7; i++) chars[i] <= chars[i+1];
            chars[7] <= char_in;
        end
    end

    assign rd_char   = chars[rd_digit];
    assign pop_char  = chars[0];
    assign pop_valid = append & ~clear & ~delete;

endmodule
