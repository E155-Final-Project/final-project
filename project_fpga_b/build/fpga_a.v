module BNN_top (
	sck,
	sdi,
	sdo,
	load,
	load_weights,
	final_char,
	done,
	cs_n_b,
	sck_b,
	sdo_b
);
	localparam [319:0] BNN_params_BNN_PARAMS = 320'h40000002f000002000000000d000002000000000800000200000000080000002f00000008;
	parameter [319:0] PARAMS = BNN_params_BNN_PARAMS;
	input wire sck;
	input wire sdi;
	output wire sdo;
	input wire load;
	input wire load_weights;
	input wire final_char;
	output wire done;
	output wire cs_n_b;
	output wire sck_b;
	output wire sdo_b;
	wire clk;
	SB_HFOSC #(.CLKHF_DIV("0b10")) hf_osc(
		.CLKHFPU(1'b1),
		.CLKHFEN(1'b1),
		.CLKHF(clk)
	);
	wire [63:0] spi_word;
	wire word_half;
	wire blank;
	wire [7:0] best_class;
	wire [($signed(PARAMS[287-:32]) * 10) - 1:0] class_counts;
	BNN_spi_mcu #(.PARAMS(PARAMS)) spi_mcu(
		.sck(sck),
		.sdi(sdi),
		.load(load),
		.sdo(sdo),
		.done(done),
		.word(spi_word),
		.word_half(word_half),
		.blank(blank),
		.best_class(best_class),
		.class_counts(class_counts)
	);
	wire new_word;
	wire load_start;
	wire load_weights_s;
	wire final_char_s;
	wire core_reset;
	BNN_sync sync(
		.clk(clk),
		.word_half(word_half),
		.load(load),
		.load_weights(load_weights),
		.final_char(final_char),
		.new_word(new_word),
		.load_start(load_start),
		.load_weights_s(load_weights_s),
		.final_char_s(final_char_s),
		.core_reset(core_reset)
	);
	wire [63:0] activations;
	wire [63:0] weight;
	wire [9:0] thresh;
	wire [4:0] word_idx;
	wire [1:0] layer;
	wire [9:0] neuron;
	wire [13:0] weight_addr;
	wire act_bit;
	wire act_we;
	memory #(.PARAMS(PARAMS)) mem(
		.clk(clk),
		.new_word(new_word),
		.load_start(load_start),
		.load_weights(load_weights_s),
		.load_data(spi_word),
		.weight_addr(weight_addr),
		.layer(layer),
		.word(word_idx),
		.neuron(neuron),
		.act_bit(act_bit),
		.act_we(act_we),
		.weight(weight),
		.thresh(thresh),
		.activations(activations)
	);
	BNN_core #(.PARAMS(PARAMS)) core(
		.clk(clk),
		.reset(core_reset),
		.done(done),
		.data_in(activations),
		.weight(weight),
		.thresh(thresh),
		.word(word_idx),
		.layer(layer),
		.neuron(neuron),
		.weight_addr(weight_addr),
		.best_class(best_class),
		.act_bit(act_bit),
		.act_we(act_we),
		.class_counts(class_counts)
	);
	BNN_spi_b spi_b(
		.clk(clk),
		.reset(core_reset),
		.done(done),
		.send(final_char_s & ~blank),
		.best_class(best_class),
		.cs_n(cs_n_b),
		.sck(sck_b),
		.sdo(sdo_b)
	);
endmodule
module SPRAM_1024KB (
	clk,
	wren,
	addr,
	mask,
	data_in,
	data_out
);
	input wire clk;
	input wire wren;
	input wire [13:0] addr;
	input wire [15:0] mask;
	input wire [63:0] data_in;
	output wire [63:0] data_out;
	SB_SPRAM256KA spram0(
		.ADDRESS(addr),
		.DATAIN(data_in[15:0]),
		.MASKWREN(mask[3:0]),
		.WREN(wren),
		.CHIPSELECT(1'b1),
		.CLOCK(clk),
		.STANDBY(1'b0),
		.SLEEP(1'b0),
		.POWEROFF(1'b1),
		.DATAOUT(data_out[15:0])
	);
	SB_SPRAM256KA spram1(
		.ADDRESS(addr),
		.DATAIN(data_in[31:16]),
		.MASKWREN(mask[7:4]),
		.WREN(wren),
		.CHIPSELECT(1'b1),
		.CLOCK(clk),
		.STANDBY(1'b0),
		.SLEEP(1'b0),
		.POWEROFF(1'b1),
		.DATAOUT(data_out[31:16])
	);
	SB_SPRAM256KA spram2(
		.ADDRESS(addr),
		.DATAIN(data_in[47:32]),
		.MASKWREN(mask[11:8]),
		.WREN(wren),
		.CHIPSELECT(1'b1),
		.CLOCK(clk),
		.STANDBY(1'b0),
		.SLEEP(1'b0),
		.POWEROFF(1'b1),
		.DATAOUT(data_out[47:32])
	);
	SB_SPRAM256KA spram3(
		.ADDRESS(addr),
		.DATAIN(data_in[63:48]),
		.MASKWREN(mask[15:12]),
		.WREN(wren),
		.CHIPSELECT(1'b1),
		.CLOCK(clk),
		.STANDBY(1'b0),
		.SLEEP(1'b0),
		.POWEROFF(1'b1),
		.DATAOUT(data_out[63:48])
	);
endmodule
module EBR_256x16 (
	clk,
	we,
	waddr,
	mask,
	wdata,
	raddr,
	rdata
);
	input wire clk;
	input wire we;
	input wire [7:0] waddr;
	input wire [15:0] mask;
	input wire [15:0] wdata;
	input wire [7:0] raddr;
	output wire [15:0] rdata;
	SB_RAM40_4K #(
		.READ_MODE(0),
		.WRITE_MODE(0)
	) ram256x16_inst(
		.RDATA(rdata),
		.RADDR({3'b000, raddr}),
		.RCLK(clk),
		.RCLKE(1'b1),
		.RE(1'b1),
		.WADDR({3'b000, waddr}),
		.WCLK(clk),
		.WCLKE(1'b1),
		.WDATA(wdata),
		.WE(we),
		.MASK(~mask)
	);
endmodule
module BNN_sync (
	clk,
	word_half,
	load,
	load_weights,
	final_char,
	new_word,
	load_start,
	load_weights_s,
	final_char_s,
	core_reset
);
	input wire clk;
	input wire word_half;
	input wire load;
	input wire load_weights;
	input wire final_char;
	output wire new_word;
	output wire load_start;
	output wire load_weights_s;
	output wire final_char_s;
	output wire core_reset;
	reg [2:0] half_sync;
	reg [2:0] load_sync;
	reg [1:0] load_weights_sync;
	reg [1:0] final_char_sync;
	always @(posedge clk) begin
		half_sync <= {half_sync[1:0], word_half};
		load_sync <= {load_sync[1:0], load};
		load_weights_sync <= {load_weights_sync[0], load_weights};
		final_char_sync <= {final_char_sync[0], final_char};
	end
	assign new_word = half_sync[2] & ~half_sync[1];
	assign load_start = load_sync[1] & ~load_sync[2];
	assign load_weights_s = load_weights_sync[1];
	assign final_char_s = final_char_sync[1];
	assign core_reset = load_sync[1] | load_weights_sync[1];
endmodule
module BNN_core (
	clk,
	reset,
	done,
	data_in,
	weight,
	thresh,
	word,
	layer,
	neuron,
	weight_addr,
	best_class,
	act_bit,
	act_we,
	class_counts
);
	localparam [319:0] BNN_params_BNN_PARAMS = 320'h40000002f000002000000000d000002000000000800000200000000080000002f00000008;
	parameter [319:0] PARAMS = BNN_params_BNN_PARAMS;
	input wire clk;
	input wire reset;
	output reg done;
	input wire [63:0] data_in;
	input wire [63:0] weight;
	input wire [9:0] thresh;
	output reg [4:0] word;
	output reg [1:0] layer;
	output reg [9:0] neuron;
	output reg [13:0] weight_addr;
	output reg [7:0] best_class;
	output wire act_bit;
	output wire act_we;
	output reg [($signed(PARAMS[287-:32]) * 10) - 1:0] class_counts;
	wire [63:0] data_xnor;
	wire [6:0] pop;
	assign data_xnor = ~(data_in ^ weight);
	popcount popcount1(
		.data_in(data_xnor),
		.count_out(pop)
	);
	localparam [($signed(PARAMS[319-:32]) * 5) - 1:0] N_WORDS = {$signed(PARAMS[223-:32]), $signed(PARAMS[159-:32]), $signed(PARAMS[95-:32]), $signed(PARAMS[31-:32])};
	localparam [($signed(PARAMS[319-:32]) * 10) - 1:0] N_NEURONS = {$signed(PARAMS[255-:32]), $signed(PARAMS[191-:32]), $signed(PARAMS[127-:32]), $signed(PARAMS[63-:32])};
	wire last_word;
	wire last_neuron;
	wire last_layer;
	assign last_word = word == N_WORDS[(($signed(PARAMS[319-:32]) - 1) - layer) * 5+:5];
	assign last_neuron = neuron == (N_NEURONS[(($signed(PARAMS[319-:32]) - 1) - layer) * 10+:10] - 1);
	assign last_layer = layer == ($signed(PARAMS[319-:32]) - 1);
	reg [9:0] sum;
	wire [9:0] sum_next;
	reg [9:0] best;
	assign sum_next = sum + pop;
	assign act_bit = sum_next >= thresh;
	assign act_we = (last_word & ~last_layer) & ~done;
	always @(posedge clk)
		if (reset) begin
			word <= 0;
			weight_addr <= 0;
			neuron <= 0;
			layer <= 0;
			sum <= 0;
			best <= 0;
			best_class <= 0;
			done <= 0;
		end
		else if (!done) begin
			if (!last_word) begin
				word <= word + 5'd1;
				weight_addr <= weight_addr + 14'd1;
				if (word != 0)
					sum <= sum_next;
			end
			else begin
				word <= 0;
				sum <= 0;
				if (last_layer) begin
					class_counts <= {sum_next, class_counts[10 * ((($signed(PARAMS[287-:32]) - 1) >= 1 ? $signed(PARAMS[287-:32]) - 1 : (($signed(PARAMS[287-:32]) - 1) + (($signed(PARAMS[287-:32]) - 1) >= 1 ? $signed(PARAMS[287-:32]) - 1 : 3 - $signed(PARAMS[287-:32]))) - 1) - ((($signed(PARAMS[287-:32]) - 1) >= 1 ? $signed(PARAMS[287-:32]) - 1 : 3 - $signed(PARAMS[287-:32])) - 1))+:10 * (($signed(PARAMS[287-:32]) - 1) >= 1 ? $signed(PARAMS[287-:32]) - 1 : 3 - $signed(PARAMS[287-:32]))]};
					if (sum_next > best) begin
						best <= sum_next;
						best_class <= neuron[7:0];
					end
				end
				if (!last_neuron)
					neuron <= neuron + 10'd1;
				else begin
					neuron <= 0;
					if (last_layer)
						done <= 1;
					else
						layer <= layer + 2'd1;
				end
			end
		end
endmodule
module BNN_thresh (
	clk,
	layer,
	neuron,
	thresh
);
	reg _sv2v_0;
	input wire clk;
	input wire [1:0] layer;
	input wire [8:0] neuron;
	output reg [9:0] thresh;
	reg [11:0] l0_rom [0:511];
	reg [11:0] l1_rom [0:511];
	reg [11:0] l2_rom [0:511];
	initial begin
		$readmemh("../../BNN/mem/l0_thresh.mem", l0_rom);
		$readmemh("../../BNN/mem/l1_thresh.mem", l1_rom);
		$readmemh("../../BNN/mem/l2_thresh.mem", l2_rom);
	end
	reg [11:0] l0_thresh;
	reg [11:0] l1_thresh;
	reg [11:0] l2_thresh;
	always @(posedge clk) begin
		l0_thresh <= l0_rom[neuron];
		l1_thresh <= l1_rom[neuron];
		l2_thresh <= l2_rom[neuron];
	end
	always @(*) begin
		if (_sv2v_0)
			;
		case (layer)
			2'd0: thresh = l0_thresh[9:0];
			2'd1: thresh = l1_thresh[9:0];
			2'd2: thresh = l2_thresh[9:0];
			default: thresh = 1'sb0;
		endcase
	end
	initial _sv2v_0 = 0;
endmodule
module BNN_spi_mcu (
	sck,
	sdi,
	load,
	sdo,
	done,
	word,
	word_half,
	blank,
	best_class,
	class_counts
);
	localparam [319:0] BNN_params_BNN_PARAMS = 320'h40000002f000002000000000d000002000000000800000200000000080000002f00000008;
	parameter [319:0] PARAMS = BNN_params_BNN_PARAMS;
	input wire sck;
	input wire sdi;
	input wire load;
	output wire sdo;
	input wire done;
	output reg [63:0] word;
	output wire word_half;
	output wire blank;
	input wire [7:0] best_class;
	input wire [($signed(PARAMS[287-:32]) * 10) - 1:0] class_counts;
	localparam signed [31:0] RESULT_BITS = ($signed(PARAMS[287-:32]) * 10) + 8;
	reg [5:0] bitcnt;
	reg [63:0] shreg;
	reg sdo_delayed;
	reg was_done;
	reg [RESULT_BITS - 1:0] result;
	reg started;
	reg ink;
	always @(posedge sck or negedge load)
		if (!load)
			bitcnt <= 0;
		else
			bitcnt <= bitcnt + 6'd1;
	always @(posedge sck) begin
		shreg <= {sdi, shreg[63:1]};
		if (load && (bitcnt == 6'd63))
			word <= {sdi, shreg[63:1]};
	end
	assign word_half = bitcnt[5];
	always @(posedge sck or negedge load)
		if (!load)
			started <= 1'b0;
		else
			started <= 1'b1;
	always @(posedge sck)
		if (load)
			ink <= (started & ink) | sdi;
	assign blank = ~ink;
	always @(posedge sck)
		if (!was_done)
			result <= (ink ? {class_counts, best_class} : {RESULT_BITS {1'sb1}});
		else
			result <= {1'b0, result[RESULT_BITS - 1:1]};
	always @(negedge sck) begin
		was_done <= done;
		sdo_delayed <= result[1];
	end
	assign sdo = (done & !was_done ? best_class[0] | ~ink : sdo_delayed);
endmodule
module BNN_spi_b (
	clk,
	reset,
	done,
	send,
	best_class,
	cs_n,
	sck,
	sdo
);
	reg _sv2v_0;
	parameter signed [31:0] SCK_HALF_CYCLES = 6;
	input wire clk;
	input wire reset;
	input wire done;
	input wire send;
	input wire [7:0] best_class;
	output reg cs_n;
	output reg sck;
	output wire sdo;
	localparam [7:0] CMD_APPEND = 8'h01;
	localparam signed [31:0] FRAME_BITS = 16;
	reg [2:0] state;
	reg [2:0] nextstate;
	reg done_d;
	wire start;
	always @(posedge clk) done_d <= done;
	assign start = (done & ~done_d) & send;
	reg [7:0] cnt;
	wire tick;
	function automatic signed [7:0] sv2v_cast_8_signed;
		input reg signed [7:0] inp;
		sv2v_cast_8_signed = inp;
	endfunction
	assign tick = cnt == sv2v_cast_8_signed(SCK_HALF_CYCLES - 1);
	reg [15:0] frame;
	reg [4:0] bits_sent;
	assign sdo = frame[0];
	reg [7:0] ascii;
	always @(*) begin
		if (_sv2v_0)
			;
		if (best_class < 8'd10)
			ascii = "0" + best_class;
		else if (best_class < 8'd36)
			ascii = ("A" + best_class) - 8'd10;
		else
			case (best_class)
				8'd36: ascii = "a";
				8'd37: ascii = "b";
				8'd38: ascii = "d";
				8'd39: ascii = "e";
				8'd40: ascii = "f";
				8'd41: ascii = "g";
				8'd42: ascii = "h";
				8'd43: ascii = "n";
				8'd44: ascii = "q";
				8'd45: ascii = "r";
				8'd46: ascii = "t";
				default: ascii = " ";
			endcase
	end
	function automatic signed [4:0] sv2v_cast_5_signed;
		input reg signed [4:0] inp;
		sv2v_cast_5_signed = inp;
	endfunction
	always @(*) begin
		if (_sv2v_0)
			;
		nextstate = state;
		case (state)
			3'd0:
				if (start)
					nextstate = 3'd1;
			3'd1:
				if (tick)
					nextstate = 3'd2;
			3'd2:
				if (tick)
					nextstate = 3'd3;
			3'd3:
				if (tick) begin
					if (bits_sent == sv2v_cast_5_signed(FRAME_BITS))
						nextstate = 3'd4;
					else
						nextstate = 3'd2;
				end
			3'd4:
				if (tick)
					nextstate = 3'd0;
			default: nextstate = 3'd0;
		endcase
	end
	always @(posedge clk)
		if (reset) begin
			state <= 3'd0;
			cnt <= 0;
			bits_sent <= 0;
			frame <= 0;
			cs_n <= 1;
			sck <= 0;
		end
		else begin
			state <= nextstate;
			cnt <= ((nextstate != state) || (state == 3'd0) ? 8'd0 : cnt + 8'd1);
			cs_n <= (nextstate == 3'd0) | (nextstate == 3'd4);
			sck <= nextstate == 3'd2;
			if ((state == 3'd0) && start) begin
				frame <= {ascii, CMD_APPEND};
				bits_sent <= 0;
			end
			else if ((state == 3'd2) && tick) begin
				frame <= {1'b0, frame[15:1]};
				bits_sent <= bits_sent + 5'd1;
			end
		end
	initial _sv2v_0 = 0;
endmodule
module popcount (
	data_in,
	count_out
);
	parameter signed [31:0] WIDTH = 64;
	input wire [WIDTH - 1:0] data_in;
	output wire [$clog2(WIDTH):0] count_out;
	assign count_out = $countones(data_in);
endmodule
module memory (
	clk,
	new_word,
	load_start,
	load_weights,
	load_data,
	weight_addr,
	layer,
	word,
	neuron,
	act_bit,
	act_we,
	weight,
	thresh,
	activations
);
	localparam [319:0] BNN_params_BNN_PARAMS = 320'h40000002f000002000000000d000002000000000800000200000000080000002f00000008;
	parameter [319:0] PARAMS = BNN_params_BNN_PARAMS;
	input wire clk;
	input wire new_word;
	input wire load_start;
	input wire load_weights;
	input wire [63:0] load_data;
	input wire [13:0] weight_addr;
	input wire [1:0] layer;
	input wire [4:0] word;
	input wire [9:0] neuron;
	input wire act_bit;
	input wire act_we;
	output wire [63:0] weight;
	output wire [9:0] thresh;
	output wire [63:0] activations;
	reg [13:0] load_addr;
	always @(posedge clk)
		if (load_start)
			load_addr <= 0;
		else if (new_word)
			load_addr <= load_addr + 14'd1;
	wire w_we;
	wire img_we;
	assign w_we = new_word & load_weights;
	assign img_we = new_word & ~load_weights;
	wire [13:0] spram_addr;
	assign spram_addr = (w_we ? load_addr : weight_addr);
	SPRAM_1024KB weight_ram(
		.clk(clk),
		.wren(w_we),
		.addr(spram_addr),
		.mask(16'hffff),
		.data_in(load_data),
		.data_out(weight)
	);
	BNN_thresh thresh_rom(
		.clk(clk),
		.layer(layer),
		.neuron(neuron[8:0]),
		.thresh(thresh)
	);
	Activation_EBR act_ram(
		.clk(clk),
		.load_we(img_we),
		.load_addr(load_addr[3:0]),
		.load_data(load_data),
		.layer(layer),
		.word(word),
		.neuron(neuron),
		.act_bit(act_bit),
		.act_we(act_we),
		.activations(activations)
	);
endmodule
module Activation_EBR (
	clk,
	load_we,
	load_addr,
	load_data,
	layer,
	word,
	neuron,
	act_bit,
	act_we,
	activations
);
	reg _sv2v_0;
	input wire clk;
	input wire load_we;
	input wire [3:0] load_addr;
	input wire [63:0] load_data;
	input wire [1:0] layer;
	input wire [4:0] word;
	input wire [9:0] neuron;
	input wire act_bit;
	input wire act_we;
	output wire [63:0] activations;
	wire rd_half;
	wire wr_half;
	assign rd_half = ~layer[0];
	assign wr_half = layer[0];
	reg [3:0] we;
	reg [7:0] waddr;
	reg [15:0] mask;
	reg [63:0] wdata;
	always @(*) begin
		if (_sv2v_0)
			;
		if (load_we) begin
			we = 4'b1111;
			waddr = {4'b1000, load_addr};
			mask = 16'hffff;
			wdata = load_data;
		end
		else begin
			we = (act_we ? 4'b0001 << neuron[5:4] : 4'b0000);
			waddr = {wr_half, 4'b0000, neuron[8:6]};
			mask = 16'b0000000000000001 << neuron[3:0];
			wdata = {64 {act_bit}};
		end
	end
	wire [7:0] raddr;
	assign raddr = {rd_half, 3'b000, word[3:0]};
	EBR_256x16 ebr0(
		.clk(clk),
		.we(we[0]),
		.waddr(waddr),
		.mask(mask),
		.wdata(wdata[15:0]),
		.raddr(raddr),
		.rdata(activations[15:0])
	);
	EBR_256x16 ebr1(
		.clk(clk),
		.we(we[1]),
		.waddr(waddr),
		.mask(mask),
		.wdata(wdata[31:16]),
		.raddr(raddr),
		.rdata(activations[31:16])
	);
	EBR_256x16 ebr2(
		.clk(clk),
		.we(we[2]),
		.waddr(waddr),
		.mask(mask),
		.wdata(wdata[47:32]),
		.raddr(raddr),
		.rdata(activations[47:32])
	);
	EBR_256x16 ebr3(
		.clk(clk),
		.we(we[3]),
		.waddr(waddr),
		.mask(mask),
		.wdata(wdata[63:48]),
		.raddr(raddr),
		.rdata(activations[63:48])
	);
	initial _sv2v_0 = 0;
endmodule