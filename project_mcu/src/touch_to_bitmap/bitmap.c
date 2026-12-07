// bitmap.c
// Pixel access for the packed 28x28 image.

#include "bitmap.h"

int bitmap_get(const uint64_t bm[BITMAP_WORDS], int row, int col)
{
    int p = row * BITMAP_WIDTH + col;
    return (int)(bm[p / 64] >> (p % 64)) & 1;
}

void bitmap_set(uint64_t bm[BITMAP_WORDS], int row, int col)
{
    int p = row * BITMAP_WIDTH + col;
    bm[p / 64] |= (uint64_t)1 << (p % 64);
}

void bitmap_clear(uint64_t bm[BITMAP_WORDS])
{
    for (int k = 0; k < BITMAP_WORDS; k++) bm[k] = 0;
}

uint8_t bitmap_byte(const uint64_t bm[BITMAP_WORDS], int i)
{
    return (uint8_t)(bm[i / 8] >> (8 * (i % 8)));
}
