// popcount.sv
// Number of 1 bits in data_in. Combinational.

module popcount #(parameter int WIDTH = 64) (
    input  logic [WIDTH-1:0]       data_in,
    output logic [$clog2(WIDTH):0] count_out
);

    assign count_out = $countones(data_in);

endmodule
