# FPGA_A — Binary Neural Network Classifier

Lattice iCE40 UP5K SG48. Hosts the 784→512→512→512→47 binary neural network
that classifies a 28×28 bitmap into one of the 47 EMNIST-balanced
classes. This FPGA is the compute brain of the system: it never touches the
displays or the trackpad, it only runs the network and forwards the result.

## Role in the pipeline

MCU  --SPI(5 MHz, Mode 0, LSB-first)-->  FPGA_A  --SPI(1 MHz, Mode 0, LSB-first)-->  FPGA_B
         image (13 x 64 b) + weights        BNN inference                              one char
         classify, return best class                                                   per finished stroke

## Function

1. **Boot:** 48 MHz `SB_HFOSC` divided to 12 MHz internal clock. Power-on reset.
2. **Weight load (once):** MCU drives `load_weights=1` and streams all 15,224
   64-bit weight words + 1,536 thresholds into the on-chip SPRAM.
3. **Inference (per image):**
   - MCU drives `load=1`, streams 13 × 64-bit image words.
   - `BNN_core` steps the network one 64-bit word per clock: `XNOR`,
     `popcount`, then threshold compare. 4 layers, ping-pong activation buffer.
   - On the output layer the 47 class counts and the argmax are latched.
   - `done` rises; MCU reads back the 60-byte result (best class + 47×10-bit
     counts).
4. **Cascade on final:** if the MCU asserted `final_char` for this image,
   `BNN_spi_b` sends a 16-bit frame `{0x01 APPEND, best_class_ascii}` over a
   3-wire SPI master to FPGA_B. Live (non-final) classifications stay on the
   terminal only.

## Interfaces

**MCU link (SPI Mode 0, LSB-first, 5 MHz, pins per `pins/BNN_top.pcf`):**
`sck`, `sdi`, `sdo`, `load`, `load_weights`, `final_char`, `done`.

**FPGA_B link (SPI Mode 0, LSB-first, 1 MHz):**
`cs_n_b`, `sck_b`, `sdo_b`.

## Build (macOS, open-source toolchain)

cd radiant_project/fpga_a
./build.sh         # sv2v -> yosys -> nextpnr-ice40 -> icepack -> iceprog

