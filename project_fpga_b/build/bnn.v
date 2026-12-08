module BNN_spi (
	sck,
	sdi,
	load,
	sdo,
	done,
	word,
	word_half,
	class_out
);
	input wire sck;
	input wire sdi;
	input wire load;
	output wire sdo;
	input wire done;
	output reg [63:0] word;
	output wire word_half;
	input wire [7:0] class_out;
	reg [5:0] bitcnt;
	reg [63:0] shreg;
	reg sdodelayed;
	reg wasdone;
	reg [7:0] resultcaptured;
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
	always @(posedge sck)
		if (!wasdone)
			resultcaptured <= class_out;
		else
			resultcaptured <= {1'b0, resultcaptured[7:1]};
	always @(negedge sck) begin
		wasdone <= done;
		sdodelayed <= resultcaptured[1];
	end
	assign sdo = (done & !wasdone ? class_out[0] : sdodelayed);
endmodule
module BNN_top (
	sck,
	sdi,
	sdo,
	load,
	load_weights,
	done
);
	localparam [319:0] BNN_params_BNN_PARAMS = 320'h40000002f000002000000000d000002000000000800000200000000080000002f00000008;
	parameter [319:0] P = BNN_params_BNN_PARAMS;
	input wire sck;
	input wire sdi;
	output wire sdo;
	input wire load;
	input wire load_weights;
	output wire done;
	wire clk;
	HSOSC #(.CLKHF_DIV(2'b10)) hf_osc(
		.CLKHFPU(1'b1),
		.CLKHFEN(1'b1),
		.CLKHF(clk)
	);
	wire [63:0] spi_word;
	wire word_half;
	wire [7:0] class_out;
	BNN_spi BNN_spi(
		.sck(sck),
		.sdi(sdi),
		.load(load),
		.sdo(sdo),
		.done(done),
		.word(spi_word),
		.word_half(word_half),
		.class_out(class_out)
	);
	reg [2:0] half_s;
	reg [2:0] load_s;
	reg [1:0] lw_s;
	always @(posedge clk) begin
		half_s <= {half_s[1:0], word_half};
		load_s <= {load_s[1:0], load};
		lw_s <= {lw_s[0], load_weights};
	end
	wire new_word;
	wire load_start;
	assign new_word = half_s[2] & ~half_s[1];
	assign load_start = load_s[1] & ~load_s[2];
	wire core_reset;
	assign core_reset = load_s[1] | lw_s[1];
	wire [63:0] data_in;
	wire [63:0] weight;
	wire [9:0] thresh;
	wire [4:0] word_idx;
	wire [1:0] layer;
	wire [9:0] neuron;
	wire [13:0] weight_addr;
	wire act_bit;
	wire act_we;
	memory #(.P(P)) memory(
		.clk(clk),
		.new_word(new_word),
		.load_start(load_start),
		.load_weights(lw_s[1]),
		.load_data(spi_word),
		.weight_addr(weight_addr),
		.layer(layer),
		.word(word_idx),
		.neuron(neuron),
		.act_bit(act_bit),
		.act_we(act_we),
		.weight(weight),
		.thresh(thresh),
		.activations(data_in)
	);
	BNN_core #(.P(P)) BNN_core(
		.clk(clk),
		.reset(core_reset),
		.done(done),
		.data_in(data_in),
		.weight(weight),
		.thresh(thresh),
		.word(word_idx),
		.layer(layer),
		.neuron(neuron),
		.weight_addr(weight_addr),
		.class_out(class_out),
		.act_bit(act_bit),
		.act_we(act_we)
	);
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
	class_out,
	act_bit,
	act_we
);
	localparam [319:0] BNN_params_BNN_PARAMS = 320'h40000002f000002000000000d000002000000000800000200000000080000002f00000008;
	parameter [319:0] P = BNN_params_BNN_PARAMS;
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
	output reg [7:0] class_out;
	output wire act_bit;
	output wire act_we;
	wire [63:0] data_xnor;
	wire [6:0] pop;
	assign data_xnor = ~(data_in ^ weight);
	popcount popcount1(
		.data_in(data_xnor),
		.count_out(pop)
	);
	localparam [($signed(P[319-:32]) * 5) - 1:0] N_WORD = {$signed(P[223-:32]), $signed(P[159-:32]), $signed(P[95-:32]), $signed(P[31-:32])};
	localparam [($signed(P[319-:32]) * 10) - 1:0] N_NEURON = {$signed(P[255-:32]), $signed(P[191-:32]), $signed(P[127-:32]), $signed(P[63-:32])};
	wire last_word;
	wire last_neuron;
	wire last_layer;
	assign last_word = word == N_WORD[(($signed(P[319-:32]) - 1) - layer) * 5+:5];
	assign last_neuron = neuron == (N_NEURON[(($signed(P[319-:32]) - 1) - layer) * 10+:10] - 1);
	assign last_layer = layer == ($signed(P[319-:32]) - 1);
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
			class_out <= 0;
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
				if (last_layer && (sum_next > best)) begin
					best <= sum_next;
					class_out <= neuron[7:0];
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
	parameter [319:0] P = BNN_params_BNN_PARAMS;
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
	wire [11:0] l0_thresh;
	wire [11:0] l1_thresh;
	wire [11:0] l2_thresh;
	BNN_ebr_rom #(
		.DEPTH(512),
		.WIDTH(12),
		.MEM_FILE("../../BNN/mem/l0_thresh.mem")
	) l0_thresh_rom(
		.clk(clk),
		.addr(neuron),
		.data(l0_thresh)
	);
	BNN_ebr_rom #(
		.DEPTH(512),
		.WIDTH(12),
		.MEM_FILE("../../BNN/mem/l1_thresh.mem")
	) l1_thresh_rom(
		.clk(clk),
		.addr(neuron),
		.data(l1_thresh)
	);
	BNN_ebr_rom #(
		.DEPTH(512),
		.WIDTH(12),
		.MEM_FILE("../../BNN/mem/l2_thresh.mem")
	) l2_thresh_rom(
		.clk(clk),
		.addr(neuron),
		.data(l2_thresh)
	);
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
module BNN_ebr_rom (
	clk,
	addr,
	data
);
	parameter signed [31:0] DEPTH = 512;
	parameter signed [31:0] WIDTH = 10;
	parameter MEM_FILE = "l0_thresh.mem";
	input wire clk;
	input wire [$clog2(DEPTH) - 1:0] addr;
	output reg [WIDTH - 1:0] data;
	reg [WIDTH - 1:0] mem [0:DEPTH - 1];
	initial $readmemh(MEM_FILE, mem);
	always @(posedge clk) data <= mem[addr];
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
	SB_RAM256x16 ram256x16_inst(
		.RDATA(rdata),
		.RADDR(raddr),
		.RCLK(clk),
		.RCLKE(1'b1),
		.RE(1'b1),
		.WADDR(waddr),
		.WCLK(clk),
		.WCLKE(1'b1),
		.WDATA(wdata),
		.WE(we),
		.MASK(~mask)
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
	SP256K spram0(
		.AD(addr),
		.DI(data_in[15:0]),
		.MASKWE(mask[3:0]),
		.WE(wren),
		.CS(1'b1),
		.CK(clk),
		.STDBY(1'b0),
		.SLEEP(1'b0),
		.PWROFF_N(1'b1),
		.DO(data_out[15:0])
	);
	SP256K spram1(
		.AD(addr),
		.DI(data_in[31:16]),
		.MASKWE(mask[7:4]),
		.WE(wren),
		.CS(1'b1),
		.CK(clk),
		.STDBY(1'b0),
		.SLEEP(1'b0),
		.PWROFF_N(1'b1),
		.DO(data_out[31:16])
	);
	SP256K spram2(
		.AD(addr),
		.DI(data_in[47:32]),
		.MASKWE(mask[11:8]),
		.WE(wren),
		.CS(1'b1),
		.CK(clk),
		.STDBY(1'b0),
		.SLEEP(1'b0),
		.PWROFF_N(1'b1),
		.DO(data_out[47:32])
	);
	SP256K spram3(
		.AD(addr),
		.DI(data_in[63:48]),
		.MASKWE(mask[15:12]),
		.WE(wren),
		.CS(1'b1),
		.CK(clk),
		.STDBY(1'b0),
		.SLEEP(1'b0),
		.PWROFF_N(1'b1),
		.DO(data_out[63:48])
	);
endmodule
module popcount (
	data_in,
	count_out
);
	reg _sv2v_0;
	parameter WIDTH = 64;
	input [WIDTH - 1:0] data_in;
	output reg [$clog2(WIDTH):0] count_out;
	always @(*) begin
		if (_sv2v_0)
			;
		count_out = $countones(data_in);
	end
	initial _sv2v_0 = 0;
endmodule
