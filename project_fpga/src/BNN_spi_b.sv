// BNN_spi_b.sv
// Sends each finished character to FPGA_B as one 16-bit frame, [0x01 APPEND][ASCII],
// LSB first, SPI mode 0. FPGA_B oversamples at 48 MHz, so each state is held
// SCK_HALF_CYCLES clocks (1 MHz sck from 12 MHz).

module BNN_spi_b #(parameter int SCK_HALF_CYCLES = 6) (
    input  logic       clk,
    input  logic       reset,
    input  logic       done,            // from BNN_core
    input  logic       send,            // 1: send this result when done rises
    input  logic [7:0] best_class,

    output logic       cs_n,
    output logic       sck,
    output logic       sdo
);

    localparam logic [7:0] CMD_APPEND = 8'h01;
    localparam int         FRAME_BITS = 16;

    typedef enum logic [2:0] {
        IDLE,       // cs_n high, wait for done
        START,      // cs_n low, first bit on sdo before the first rising edge
        SCK_HIGH,   // FPGA_B samples sdo
        SCK_LOW,    // next bit goes on sdo
        STOP        // cs_n high again, FPGA_B takes the frame
    } state_t;

    state_t state, nextstate;

    // start on the rising edge of done
    logic done_d, start;
    always_ff @(posedge clk) done_d <= done;
    assign start = done & ~done_d & send;

    // every state but IDLE lasts SCK_HALF_CYCLES
    logic [7:0] cnt;
    logic       tick;
    assign tick = (cnt == 8'(SCK_HALF_CYCLES - 1));

    logic [FRAME_BITS-1:0] frame;       // shifts out LSB first
    logic [4:0]            bits_sent;
    assign sdo = frame[0];

    // class index -> ASCII, as in the MCU's classes.c but lowercase sent as uppercase
    logic [7:0] ascii;
    always_comb
        if      (best_class < 8'd10) ascii = "0" + best_class;
        else if (best_class < 8'd36) ascii = "A" + best_class - 8'd10;
        else case (best_class)
            8'd36:   ascii = "A";
            8'd37:   ascii = "B";
            8'd38:   ascii = "D";
            8'd39:   ascii = "E";
            8'd40:   ascii = "F";
            8'd41:   ascii = "G";
            8'd42:   ascii = "H";
            8'd43:   ascii = "N";
            8'd44:   ascii = "Q";
            8'd45:   ascii = "R";
            8'd46:   ascii = "T";
            default: ascii = " ";       // not a class: blank digit
        endcase

    // next state
    always_comb begin
        nextstate = state;
        case (state)
            IDLE:     if (start) nextstate = START;
            START:    if (tick)  nextstate = SCK_HIGH;
            SCK_HIGH: if (tick)  nextstate = SCK_LOW;
            SCK_LOW:  if (tick) begin
                          if (bits_sent == 5'(FRAME_BITS)) nextstate = STOP;
                          else                             nextstate = SCK_HIGH;
                      end
            STOP:     if (tick)  nextstate = IDLE;
            default:             nextstate = IDLE;
        endcase
    end

    // state, counters and registered outputs (no glitches on sck or cs_n)
    always_ff @(posedge clk) begin
        if (reset) begin
            state     <= IDLE;
            cnt       <= 0;
            bits_sent <= 0;
            frame     <= 0;
            cs_n      <= 1;
            sck       <= 0;
        end
        else begin
            state <= nextstate;
            cnt   <= (nextstate != state || state == IDLE) ? 8'd0 : cnt + 8'd1;
            cs_n  <= (nextstate == IDLE) | (nextstate == STOP);
            sck   <= (nextstate == SCK_HIGH);

            if (state == IDLE && start) begin           // load the frame
                frame     <= {ascii, CMD_APPEND};
                bits_sent <= 0;
            end
            else if (state == SCK_HIGH && tick) begin   // falling edge: next bit
                frame     <= {1'b0, frame[FRAME_BITS-1:1]};
                bits_sent <= bits_sent + 5'd1;
            end
        end
    end

endmodule
