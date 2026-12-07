// EBR_256x16.sv  (yosys/nextpnr-ice40 copy)
// One iCE40 EBR block configured 256 x 16 with a registered read.
// mask is 1 = write this bit; the primitive's MASK is the opposite.
//
// Changes from project_fpga/src/EBR_256x16.sv (Lattice Radiant source):
//   - SB_RAM256x16 (Lattice convenience alias) replaced with SB_RAM40_4K
//     (yosys primitive) in its default 256x16 configuration
//     (READ_MODE = WRITE_MODE = 0, both defaults). RADDR/WADDR are zero-padded
//     from 8 to 11 bits to match the SB_RAM40_4K port width; only the low
//     8 bits are consulted in 256x16 mode.

module EBR_256x16 (
    input  logic        clk,
    input  logic        we,
    input  logic [7:0]  waddr,
    input  logic [15:0] mask,
    input  logic [15:0] wdata,
    input  logic [7:0]  raddr,
    output logic [15:0] rdata
);

    SB_RAM40_4K #(
        .READ_MODE  (0),    // 256x16
        .WRITE_MODE (0)
    ) ram256x16_inst (
        .RDATA (rdata),
        .RADDR ({3'b000, raddr}),
        .RCLK  (clk),
        .RCLKE (1'b1),
        .RE    (1'b1),
        .WADDR ({3'b000, waddr}),
        .WCLK  (clk),
        .WCLKE (1'b1),
        .WDATA (wdata),
        .WE    (we),
        .MASK  (~mask)
    );

endmodule
