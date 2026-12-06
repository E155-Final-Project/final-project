// EBR_256x16.sv
// One iCE40 EBR block (SB_RAM256x16) with a registered read.
// mask is 1 = write this bit; the primitive's MASK is the opposite.
module EBR_256x16 (
    input  logic        clk,
    input  logic        we,
    input  logic [7:0]  waddr,
    input  logic [15:0] mask,
    input  logic [15:0] wdata,
    input  logic [7:0]  raddr,
    output logic [15:0] rdata
);

    SB_RAM256x16 ram256x16_inst (
        .RDATA(rdata),
        .RADDR(raddr),
        .RCLK (clk),
        .RCLKE(1'b1),
        .RE   (1'b1),
        .WADDR(waddr),
        .WCLK (clk),
        .WCLKE(1'b1),
        .WDATA(wdata),
        .WE   (we),
        .MASK (~mask)
    );

endmodule
