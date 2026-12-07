// spi_master_cascade.sv
// SPI master for the FPGA_B -> FPGA_B_2 cascade link.
//
// Author: Haspard Murphy   Created: 2026-12-03
//
// Mode 0, LSB-first, 2-byte frame: [cmd][data].
//   First byte on wire is cmd (LSB first), second byte is data (LSB first).
//   Matches spi_slave_b expected format on the receiving FPGA.
//
// cmd values: 0x01 = APPEND, 0x02 = CLEAR, 0x03 = DELETE.
//
// Timing: CPOL=0, SCK idle low. Master drives MOSI during SCK-low,
// slave samples on SCK rising edge, master shifts on SCK falling edge.
// CS asserts one half-period before the first rising edge and deasserts
// one half-period after the last falling edge.
//
// Back-to-back: a new tx_start while busy=1 is silently dropped. Given
// debounced button presses >= ~11 ms apart and FPGA_A SPI frames tens of
// us apart, a cascade frame (< 6 us at CLKS_PER_HALF=8) never collides
// in this project. Add a pending FIFO here if that changes.

module spi_master_cascade #(
    parameter int CLKS_PER_HALF = 8   // 48 MHz / (2 * CLKS_PER_HALF) = 3 MHz SCK
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       tx_start,
    input  logic [7:0] tx_cmd,
    input  logic [7:0] tx_data,
    output logic       sck_out,
    output logic       mosi_out,
    output logic       cs_n_out,
    output logic       busy
);
    localparam int CW = $clog2(CLKS_PER_HALF + 1);

    typedef enum logic [1:0] {IDLE, SCK_LOW, SCK_HIGH, CS_HOLD} state_t;
    state_t state;

    logic [CW-1:0] cnt;
    logic [4:0]    bit_idx;      // 0..15
    logic [15:0]   shifter;
    logic          sck_r, cs_r;

    assign sck_out  = sck_r;
    assign mosi_out = shifter[0];
    assign cs_n_out = cs_r;
    assign busy     = (state != IDLE);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state   <= IDLE;
            cnt     <= '0;
            bit_idx <= '0;
            shifter <= '0;
            sck_r   <= 1'b0;
            cs_r    <= 1'b1;
        end else begin
            case (state)
                IDLE: begin
                    sck_r <= 1'b0;
                    cs_r  <= 1'b1;
                    cnt   <= '0;
                    if (tx_start) begin
                        shifter <= {tx_data, tx_cmd};   // cmd LSB sent first
                        bit_idx <= 5'd0;
                        cs_r    <= 1'b0;
                        state   <= SCK_LOW;
                    end
                end

                SCK_LOW: begin
                    sck_r <= 1'b0;
                    if (cnt == CLKS_PER_HALF - 1) begin
                        cnt   <= '0;
                        sck_r <= 1'b1;                   // rising: slave samples
                        state <= SCK_HIGH;
                    end else cnt <= cnt + 1'b1;
                end

                SCK_HIGH: begin
                    sck_r <= 1'b1;
                    if (cnt == CLKS_PER_HALF - 1) begin
                        cnt   <= '0;
                        sck_r <= 1'b0;                   // falling: master shifts
                        if (bit_idx == 5'd15) begin
                            state <= CS_HOLD;
                        end else begin
                            shifter <= {1'b0, shifter[15:1]};
                            bit_idx <= bit_idx + 1'b1;
                            state   <= SCK_LOW;
                        end
                    end else cnt <= cnt + 1'b1;
                end

                CS_HOLD: begin
                    sck_r <= 1'b0;
                    if (cnt == CLKS_PER_HALF - 1) begin
                        cnt   <= '0;
                        cs_r  <= 1'b1;
                        state <= IDLE;
                    end else cnt <= cnt + 1'b1;
                end
            endcase
        end
    end
endmodule
