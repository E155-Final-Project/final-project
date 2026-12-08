// debouncer.sv
// Button debouncer for the delete pushbutton.
//
// 2-FF synchronizer, then 4 agreeing samples at an
// interval set by SAMPLE_BITS. At 24 MHz clk with SAMPLE_BITS = 17, samples
// arrive every 2^17 cycles (~5.46 ms), so a full transition settles in
// about 4 * 5.46 ~= 22 ms.

module debouncer #(
    parameter int SAMPLE_BITS = 17
) (
    input  logic clk,
    input  logic rst_n,
    input  logic btn_n,
    output logic press_pulse
);
    logic btn_sync0, btn_sync1;
    logic [SAMPLE_BITS-1:0] sample_cnt;
    logic sample_strobe;
    logic [3:0] shift_reg;
    logic [3:0] new_samples;
    logic stable_pressed, stable_prev;

    // 2-FF synchronizer, idle high
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            btn_sync0 <= 1'b1;
            btn_sync1 <= 1'b1;
        end else begin
            btn_sync0 <= btn_n;
            btn_sync1 <= btn_sync0;
        end
    end

    // Free-running sample-strobe counter
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) sample_cnt <= '0;
        else        sample_cnt <= sample_cnt + 1'b1;
    end
    assign sample_strobe = (sample_cnt == '0);

    // 4-sample agreement ladder (1 = pressed, since btn_sync1 is active-low)
    assign new_samples = {shift_reg[2:0], ~btn_sync1};

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            shift_reg      <= 4'b0000;
            stable_pressed <= 1'b0;
        end else if (sample_strobe) begin
            shift_reg <= new_samples;
            if      (new_samples == 4'b1111) stable_pressed <= 1'b1;
            else if (new_samples == 4'b0000) stable_pressed <= 1'b0;
        end
    end

    // 1-cycle pulse on released -> pressed edge
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) stable_prev <= 1'b0;
        else        stable_prev <= stable_pressed;
    end

    assign press_pulse = stable_pressed & ~stable_prev;
endmodule
