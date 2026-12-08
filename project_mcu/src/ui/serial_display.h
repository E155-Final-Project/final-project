// serial_display.h
// Live view on a serial terminal: status, touchpad, prediction and the 28x28 image.

#ifndef SERIAL_DISPLAY_H
#define SERIAL_DISPLAY_H

#include <stdint.h>
#include "bitmap.h"
#include "stroke.h"

/* Character output: uart_putc on the MCU, fputc on the laptop. */
typedef void (*char_out_function)(char c);

/* One frame of the live ANSI terminal view (23 rows x 110 columns). */
typedef struct {
    const int16_t   *delta;             /* touchpad: delta[tx * stride + rx] */
    uint8_t          stride, n_rx, n_tx;
    uint32_t         frame, i2c_fps, term_fps;

    stroke_state_t   state;
    uint8_t          fingers;
    uint16_t         x, y;
    stroke_stats_t   stats;

    int              smoke_pass, smoke_total;   /* smoke_pass < 0: not run */
    char             pred;                      /* last class character, '-' none */
    const char      *pred_status;
    uint32_t         cls_per_s, cls_us;
    const char      *text;                      /* finished characters */

    const uint64_t  *bm;                /* 28x28 image, drawn only when draw_bm */
    const char      *bm_label;
    int              draw_bm;
    const uint16_t  *counts;            /* 47 class counts for the bar graph, NULL: none */
} serial_frame_t;

void serial_display_begin(char_out_function out);   /* clear screen, hide cursor */
void serial_display_end(void);                      /* cursor below the view, shown */
void serial_display_frame(const serial_frame_t *f); /* image and graph only if f->draw_bm */

/* Print a 28x28 bitmap, one row per line. */
void bitmap_print(const uint64_t bm[BITMAP_WORDS], char_out_function out);

#endif
