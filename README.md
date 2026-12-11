# E155 final project: touchscreen to character BNN

You draw a letter or digit on a trackpad, and a binary neural network (BNN) running on an FPGA works out which of 47 character classes it is. Recognized characters appear on 14-segment displays, and a serial terminal on a laptop shows the drawing and the network's guess.

Built by Pierce Clark and Haspard Murphy. The project website is at https://e155-final-project.github.io/final-project/.

## How it works

1. The MCU (STM32L432KC) reads an Azoteq trackpad over I²C, records the stroke and turns it into a 28×28 black and white image.
2. It sends the image over SPI to FPGA_A, which runs the BNN and returns the best class and a score for each class. The MCU loads the network's weights into FPGA_A over the same link at startup.
3. When the drawing is finished, FPGA_A passes the character over SPI to FPGA_B.
4. FPGA_B shows the newest eight characters and passes older ones to FPGA_B_2, which shows the next eight. Buttons on FPGA_B delete a character or add a space.

![System block diagram: the trackpad and serial terminal connect to the MCU, which connects to FPGA_A, then FPGA_B, then FPGA_B_2](website/images/block_diagrams/system_block.png)

## Where to find things

| Folder | What it holds | Start with |
|---|---|---|
| [`project_mcu/`](project_mcu) | MCU firmware, drivers and host tests | [`main.c`](project_mcu/src/app/main.c) (main loop), [`touch_to_bitmap/`](project_mcu/src/touch_to_bitmap) (stroke capture and rasterizer), [`IQS5xx.c`](project_mcu/src/touchpad/IQS5xx.c) (trackpad driver), [`fpga_link.c`](project_mcu/src/fpga/fpga_link.c) (SPI link to FPGA_A), [`serial_display.c`](project_mcu/src/ui/serial_display.c) (terminal), [`pins.h`](project_mcu/lib/pins.h) (pinout), [`test/`](project_mcu/test) (host tests) |
| [`project_fpga_BNN/`](project_fpga_BNN) | FPGA_A, the BNN | [`BNN_top.sv`](project_fpga_BNN/src/BNN_top.sv) (top level), [`BNN_core.sv`](project_fpga_BNN/src/BNN_core.sv) (the network), [`sim/`](project_fpga_BNN/sim) (testbenches), [`final.pdc`](project_fpga_BNN/radiant_project/final_project/final.pdc) (pins) |
| [`project_fpga_display01/`](project_fpga_display01) | FPGA_B, the first two displays and the buttons | [`fpga_b_top.sv`](project_fpga_display01/radiant_project/fpga_b_top.sv) (top level), [`fpga_b_top.pcf`](project_fpga_display01/radiant_project/pins/fpga_b_top.pcf) (pins) |
| [`project_fpga_display02/`](project_fpga_display02) | FPGA_B_2, the last two displays | [`fpga_b_2_top.sv`](project_fpga_display02/radiant_project/fpga_b_2_top.sv) (top level), [`fpga_b_2_top.pcf`](project_fpga_display02/radiant_project/pins/fpga_b_2_top.pcf) (pins) |
| [`BNN/`](BNN) | Training code and the trained network | [`README.md`](BNN/README.md) (file formats and bit layout), [`src/`](BNN/src) (training and vector generation), [`mem/`](BNN/mem) (weights and thresholds), [`vectors/`](BNN/vectors) (test images and expected results) |
| [`hardware/`](hardware) | KiCad schematics | [`e155_final-project_system.kicad_pro`](hardware/schematics/e155_final-project_system/e155_final-project_system.kicad_pro) (KiCad project) |
| [`website/`](website) | Quarto source for the website | [`final-report.qmd`](website/final-report.qmd) (final report), [`block_diagrams/`](website/images/block_diagrams) (draw.io files and images) |
| [`.github/workflows/`](.github/workflows) | Website deployment | [`publish.yml`](.github/workflows/publish.yml) |

## Building

### MCU firmware

Open [`mcu_firmware.emProject`](project_mcu/mcu_firmware.emProject) in SEGGER Embedded Studio. ARM's [CMSIS_5](https://github.com/ARM-software/CMSIS_5) library isn't in the repo, so put a copy at `project_mcu/CMSIS_5` first.

The rasterizer, stroke and weight tests run on a computer with GCC and make:

```
cd project_mcu
make all
```

If the network is retrained, run `python3 tools/mem2c.py --out-dir src/fpga` from `project_mcu` to rebuild the weight arrays in the firmware.

### FPGAs

For FPGA_A, open [`final_project.rdf`](project_fpga_BNN/radiant_project/final_project/final_project.rdf) in Lattice Radiant. The project file doesn't list `final.pdc`, so add it as a constraint file if Radiant doesn't show it.

The two display folders hold only the SystemVerilog source and pin constraints, with no project file.

### Network

The trained weights are already in `BNN/mem`, so this is only needed to retrain. It needs Python 3.12, and the dataset is about 1 GB.

```
cd BNN
make venv data
make train
make vectors
```

### Website

The website in `website` is published to https://e155-final-project.github.io/final-project/ whenever changes to it are pushed to `main`. To preview it locally, install Quarto and run `quarto preview website`.
