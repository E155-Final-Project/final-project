#ifndef SERIAL_DISPLAY_H
#define SERIAL_DISPLAY_H

#include <stdint.h>
#include "bitmap_print.h"   // char_out_function
#include "stroke.h"         // stroke_state_t, stroke_stats_t

/* Clear the terminal and hide the cursor; all output goes through out. */
void serial_display_begin(char_out_function out);

/* Show the cursor again. */
void serial_display_end(void);

/* Draw the delta grid as ASCII ('.' off, 'o' low, '#' high) under a header
 * with the frame count and rates. delta[tx * stride + rx], n_rx x n_tx used. */
void serial_display_delta(const int16_t * delta, uint8_t stride,
                          uint8_t n_rx, uint8_t n_tx,
                          uint32_t frame, uint32_t i2c_fps, uint32_t term_fps);

/* Draw the stroke status line under the delta grid: capture state, fingers,
 * finger 1 X/Y, point and stroke counts. If draw_bm, also draw the 28x28
 * bitmap ('#' ink) under a "28x28 <label>" line; otherwise the bitmap already
 * on screen is left alone. Call right after serial_display_delta(). */
void serial_display_stroke(stroke_state_t state, uint8_t fingers,
                           uint16_t x, uint16_t y, const stroke_stats_t * st,
                           const uint64_t bm[BITMAP_WORDS], const char * label,
                           int draw_bm);

#endif // SERIAL_DISPLAY_H
