#!/usr/bin/env bash
# build.sh - sv2v -> yosys -> nextpnr -> icepack for FPGA_A (BNN_top),
# iCE40 UP5K SG48. Run from project_fpga/radiant_project/fpga_a/.
# Output: ../../build/fpga_a.bin (flash with: iceprog ../../build/fpga_a.bin).
#
# yosys 0.71 can't parse SystemVerilog packages / struct parameters, so sv2v
# lowers everything to plain Verilog first.

set -euo pipefail

cd "$(dirname "$0")"
BUILD=../../build
mkdir -p "$BUILD"

# Edited local copies (yosys-friendly primitives):
LOCAL_SV="BNN_top.sv SPRAM_1024KB.sv EBR_256x16.sv"

# Unchanged sources, pulled from Pierce's Radiant tree:
UPSTREAM_SV="
  ../../src/BNN_params.sv
  ../../src/BNN_sync.sv
  ../../src/BNN_core.sv
  ../../src/BNN_thresh.sv
  ../../src/BNN_spi_mcu.sv
  ../../src/BNN_spi_b.sv
  ../../src/popcount.sv
  ../../src/memory.sv
  ../../src/Activation_EBR.sv
"

# BNN_params.sv must come first so the package is defined before uses.
sv2v --top=BNN_top -w "$BUILD/fpga_a.v" ../../src/BNN_params.sv $LOCAL_SV $UPSTREAM_SV

yosys -q -p "synth_ice40 -top BNN_top -json $BUILD/fpga_a.json" $BUILD/fpga_a.v

nextpnr-ice40 --up5k --package sg48 \
  --json $BUILD/fpga_a.json \
  --pcf  pins/BNN_top.pcf \
  --asc  $BUILD/fpga_a.asc

icepack $BUILD/fpga_a.asc $BUILD/fpga_a.bin

ls -l $BUILD/fpga_a.bin
