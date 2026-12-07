// history_stack.sv
// Ring-buffer LIFO stack for the delete-undo feature.
//
// Author: Haspard Murphy   Created: 2026-12-03
//
// Push on cascade-send (append cascading outward); pop on confirmed
// delete. When full, a new push overwrites the oldest entry (wptr wraps),
// so the stack always holds the most recent DEPTH chars of history.
// Pop from empty returns 8'h20 (blank) so an empty-stack delete leaves
// chars[0] blank rather than garbage.
//
// Reset clears the stack (level = 0).
//
// DEPTH must be a power of two so wptr wraps naturally.

module history_stack #(
    parameter int DEPTH = 64
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       push,
    input  logic [7:0] push_data,
    input  logic       pop,
    output logic [7:0] pop_data,
    output logic       empty
);
    localparam int AW = $clog2(DEPTH);

    logic [7:0]    mem [DEPTH-1:0];
    logic [AW:0]   level;
    logic [AW-1:0] wptr;

    wire           full    = (level == DEPTH);
    wire [AW-1:0]  top_ptr = wptr - 1'b1;   // wraps when DEPTH is a power of 2

    assign empty    = (level == 0);
    assign pop_data = empty ? 8'h20 : mem[top_ptr];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            level <= '0;
            wptr  <= '0;
        end else begin
            if (push && !pop) begin
                mem[wptr] <= push_data;
                wptr      <= wptr + 1'b1;
                if (!full) level <= level + 1'b1;
            end else if (pop && !push && !empty) begin
                wptr  <= wptr - 1'b1;
                level <= level - 1'b1;
            end
            // simultaneous push+pop: caller guarantees mutual exclusion
        end
    end
endmodule
