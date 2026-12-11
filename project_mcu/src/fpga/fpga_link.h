// fpga_link.h
// SPI link to the BNN on FPGA_A.

#ifndef FPGA_LINK_H_INCLUDED
#define FPGA_LINK_H_INCLUDED

#include <stdint.h>
#include "bitmap.h"
#include "classes.h"

/* SPI mode 0, LSB first. Classify: send the image with load high, wait for done,
 * then read the best class and 47 10-bit counts (60 bytes). */

#define FPGA_RESULT_BYTES 60
#define FPGA_NO_CLASS     0xFF     /* blank image or done never rose */

void fpga_link_init(void);        /* control pins as outputs, all low */
void fpga_link_done_isr(void);     /* EXTI0, done rising */

/* Once per boot, before any fpga_classify(). Also waits out the throwaway
 * inference the FPGA runs right after a weight load. */
void fpga_load_weights(void);

/* Fills all 47 counts and returns their argmax. FPGA_NO_CLASS for a blank
 * image or a done timeout, and then counts is left alone.
 * final: this is a finished character, so FPGA_A also sends it to FPGA_B. */
uint8_t fpga_classify(const uint64_t bm[BITMAP_WORDS], uint16_t counts[NUM_CLASSES], int final);

#endif
