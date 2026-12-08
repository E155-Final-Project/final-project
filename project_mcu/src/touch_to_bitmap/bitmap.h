// bitmap.h
// 28x28 binary image in 13 64-bit words: pixel row*28+col is bit p%64 of word p/64.

#ifndef BITMAP_H
#define BITMAP_H

#include <stdint.h>

#define BITMAP_WIDTH  28
#define BITMAP_HEIGHT 28
#define BITMAP_PIXELS (BITMAP_WIDTH * BITMAP_HEIGHT)     // 784
#define BITMAP_WORDS  ((BITMAP_PIXELS + 63) / 64)        // 13
#define BITMAP_BYTES  (BITMAP_WORDS * 8)                 // 104

// row and col are 0..27 (not checked)
int     bitmap_get(const uint64_t bm[BITMAP_WORDS], int row, int col);
void    bitmap_set(uint64_t bm[BITMAP_WORDS], int row, int col);
void    bitmap_clear(uint64_t bm[BITMAP_WORDS]);

// Byte i holds pixels 8i..8i+7, pixel 8i in bit 0, so an LSB-first SPI
// sends pixel 0 first. Done with shifts so byte order doesn't matter.
uint8_t bitmap_byte(const uint64_t bm[BITMAP_WORDS], int i);

#endif
