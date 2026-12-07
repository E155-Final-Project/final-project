// SPRAM_1024KB.sv  (yosys/nextpnr-ice40 copy)
// Four SPRAM blocks side by side: 16,384 x 64 bits. Reads take one clock.
//
// Changes from project_fpga/src/SPRAM_1024KB.sv (Lattice Radiant source):
//   - SP256K instances renamed to SB_SPRAM256KA (yosys primitive) with the
//     corresponding port rename (AD->ADDRESS, DI->DATAIN, MASKWE->MASKWREN,
//     WE->WREN, CS->CHIPSELECT, CK->CLOCK, STDBY->STANDBY, PWROFF_N->POWEROFF,
//     DO->DATAOUT). Polarities match: POWEROFF is active-low like PWROFF_N.

module SPRAM_1024KB (
    input  logic        clk,
    input  logic        wren,      // 1 = write, 0 = read
    input  logic [13:0] addr,      // word address, shared by all 4 blocks
    input  logic [15:0] mask,      // 1 bit per nibble, 1 = write that nibble
    input  logic [63:0] data_in,
    output logic [63:0] data_out
);

    SB_SPRAM256KA spram0 (
        .ADDRESS    (addr),
        .DATAIN     (data_in[15:0]),
        .MASKWREN   (mask[3:0]),
        .WREN       (wren),
        .CHIPSELECT (1'b1),
        .CLOCK      (clk),
        .STANDBY    (1'b0),
        .SLEEP      (1'b0),
        .POWEROFF   (1'b1),         // active low: 1 = powered on
        .DATAOUT    (data_out[15:0])
    );

    SB_SPRAM256KA spram1 (
        .ADDRESS    (addr),
        .DATAIN     (data_in[31:16]),
        .MASKWREN   (mask[7:4]),
        .WREN       (wren),
        .CHIPSELECT (1'b1),
        .CLOCK      (clk),
        .STANDBY    (1'b0),
        .SLEEP      (1'b0),
        .POWEROFF   (1'b1),
        .DATAOUT    (data_out[31:16])
    );

    SB_SPRAM256KA spram2 (
        .ADDRESS    (addr),
        .DATAIN     (data_in[47:32]),
        .MASKWREN   (mask[11:8]),
        .WREN       (wren),
        .CHIPSELECT (1'b1),
        .CLOCK      (clk),
        .STANDBY    (1'b0),
        .SLEEP      (1'b0),
        .POWEROFF   (1'b1),
        .DATAOUT    (data_out[47:32])
    );

    SB_SPRAM256KA spram3 (
        .ADDRESS    (addr),
        .DATAIN     (data_in[63:48]),
        .MASKWREN   (mask[15:12]),
        .WREN       (wren),
        .CHIPSELECT (1'b1),
        .CLOCK      (clk),
        .STANDBY    (1'b0),
        .SLEEP      (1'b0),
        .POWEROFF   (1'b1),
        .DATAOUT    (data_out[63:48])
    );

endmodule
