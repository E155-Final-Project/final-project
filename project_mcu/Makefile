CC      = gcc
INC     = -Isrc/app -Isrc/touchpad -Isrc/touch_to_bitmap -Isrc/fpga -Isrc/ui -Isrc/tests -Itest/support
# The test strokes were recorded on the Trill pad: rasterize them without the
# IQS5xx orientation flips that config.h sets for the board.
ORIENT  = -DRAST_SWAP_XY=0 -DRAST_FLIP_X=0 -DRAST_FLIP_Y=0
CFLAGS  = -std=c11 -Wall -Wextra -O2 $(ORIENT) $(INC)
BUILD   = build

# Every header in src/ and test/: any change rebuilds the tests
HEADERS = $(wildcard src/*/*.h test/support/*.h)

# Shared pieces
SUPPORT_MEM    = test/support/mem_io.c
SUPPORT_GOLDEN = test/support/golden.c
SUPPORT_STROKE = test/support/strokes.c

RASTER_SRCS  = src/touch_to_bitmap/bitmap.c src/ui/serial_display.c src/ui/classes.c src/touch_to_bitmap/rasterize.c \
               $(SUPPORT_MEM) $(SUPPORT_STROKE) $(SUPPORT_GOLDEN) test/host_rasterize.c
WEIGHTS_SRCS = src/fpga/weights.c $(SUPPORT_MEM) test/test_weights.c
STROKE_SRCS  = src/touch_to_bitmap/bitmap.c src/touch_to_bitmap/stroke.c src/touch_to_bitmap/rasterize.c $(SUPPORT_STROKE) test/test_stroke.c

.PHONY: all test weights stroke clean

# make all: every pass/fail test
all: test weights stroke

test: $(BUILD)/host_rasterize
	./$<
weights: $(BUILD)/test_weights
	./$<
stroke: $(BUILD)/test_stroke
	./$<

$(BUILD)/host_rasterize: $(RASTER_SRCS)  $(HEADERS) | $(BUILD)
	$(CC) $(CFLAGS) $(RASTER_SRCS) -o $@
$(BUILD)/test_weights:   $(WEIGHTS_SRCS) $(HEADERS) | $(BUILD)
	$(CC) $(CFLAGS) $(WEIGHTS_SRCS) -o $@
$(BUILD)/test_stroke:    $(STROKE_SRCS)  $(HEADERS) | $(BUILD)
	$(CC) $(CFLAGS) $(STROKE_SRCS) -o $@

$(BUILD):
	mkdir -p $@

clean:
	rm -rf $(BUILD)
