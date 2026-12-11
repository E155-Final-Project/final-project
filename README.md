# E155 final project: touchscreen to character BNN

Draw a letter or digit on the trackpad with your finger, and it appears on a 14-segment display. A binarized neural network (BNN) running on an FPGA figures out which character you drew.

Made by Pierce Clark and Haspard Murphy. You can read more on our [project website](https://e155-final-project.github.io/final-project/).

## How it works

1. The MCU (STM32L432KC) reads the trackpad over I²C and turns your strokes into a 28×28 black and white image.
2. It sends the image over SPI to FPGA_A, which runs the BNN. FPGA_A sends back its best guess and a score for each of its 47 characters.
3. When you finish a character, FPGA_A sends it to FPGA_B, which shows the newest eight characters. Older ones move to FPGA_B_2, which shows the next eight.
4. Two buttons on FPGA_B delete a character or add a space.

The FPGA starts without any weights, so the MCU loads them over SPI every time it powers on. You can also watch the drawing and the guesses in a serial terminal on a laptop.

## Where to find things

| Folder | What's in it | Where to start |
|---|---|---|
| [`project_mcu/`](project_mcu) | MCU firmware | [`main.c`](project_mcu/src/app/main.c) is the main loop, [`touch_to_bitmap/`](project_mcu/src/touch_to_bitmap) turns strokes into an image, and [`pins.h`](project_mcu/lib/pins.h) has the pinout |
| [`project_fpga_BNN/`](project_fpga_BNN) | FPGA_A, which runs the BNN | [`BNN_top.sv`](project_fpga_BNN/src/BNN_top.sv) is the top level, and [`BNN_core.sv`](project_fpga_BNN/src/BNN_core.sv) is the network |
| [`project_fpga_display01/`](project_fpga_display01) | FPGA_B, the first two displays and the buttons | [`fpga_b_top.sv`](project_fpga_display01/radiant_project/fpga_b_top.sv) |
| [`project_fpga_display02/`](project_fpga_display02) | FPGA_B_2, the last two displays | [`fpga_b_2_top.sv`](project_fpga_display02/radiant_project/fpga_b_2_top.sv) |
| [`BNN/`](BNN) | Training code and the trained weights | Its [README](BNN/README.md) explains the file formats |
| [`hardware/`](hardware) | KiCad schematics | [The KiCad project](hardware/schematics/e155_final-project_system/e155_final-project_system.kicad_pro) |
| [`website/`](website) | The project website | [`final-report.qmd`](website/final-report.qmd) is the final report |

## Building it

### MCU

Put a copy of ARM's [CMSIS_5](https://github.com/ARM-software/CMSIS_5) library at `project_mcu/CMSIS_5`, since it isn't in this repo. Then open [`mcu_firmware.emProject`](project_mcu/mcu_firmware.emProject) in SEGGER Embedded Studio.

You can test the rasterizer, stroke capture and weights on a computer with GCC and make:

```
cd project_mcu
make all
```

### FPGAs

For FPGA_A, open [`final_project.rdf`](project_fpga_BNN/radiant_project/final_project/final_project.rdf) in Lattice Radiant. If Radiant doesn't list [`final.pdc`](project_fpga_BNN/radiant_project/final_project/final.pdc), add it yourself, because it has the pin assignments.

The two display FPGAs have no project file, only the SystemVerilog and the pins ([FPGA_B](project_fpga_display01/radiant_project/pins/fpga_b_top.pcf), [FPGA_B_2](project_fpga_display02/radiant_project/pins/fpga_b_2_top.pcf)).

### Retraining the BNN

The trained weights are already in `BNN/mem`, so you only need this to change the network. It takes Python 3.12 and a dataset of about 1 GB.

```
cd BNN
make venv data
make train
make vectors
```

Then run `python3 tools/mem2c.py --out-dir src/fpga` from `project_mcu` to put the new weights in the firmware.

### Website

Pushing a change in `website` to `main` publishes it to the project website. To preview it first, install Quarto and run `quarto preview website`.
