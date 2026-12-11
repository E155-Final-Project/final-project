// stroke.h
// Collects trackpad samples into the strokes of one character. A character
// ends once the finger has been up for STROKE_END_GAP_MS.

#ifndef STROKE_H
#define STROKE_H

#include <stdint.h>
#include "rasterize.h"

typedef struct {
    uint16_t x;
    uint16_t y;
    uint32_t touching;  /* nonzero while a finger is down */
} touch_sample_t;

typedef enum {
    STROKE_IDLE = 0,
    STROKE_CAPTURING,
    STROKE_PENDING,
    STROKE_READY,
} stroke_state_t;

typedef struct {
    uint16_t n_points;
    uint16_t n_strokes;
    uint8_t overflow;
} stroke_stats_t;

void stroke_reset(void);                                                 // empty, back to IDLE
stroke_state_t stroke_feed(const touch_sample_t *s, uint32_t now_ms);   // one sample per frame
stroke_state_t stroke_state(void);                                      // READY sticks until stroke_reset()

// Points for rasterize(), with a break between strokes. They belong to this
// module and can change on the next stroke_feed().
void stroke_get(const stroke_pt_t **pts, uint16_t *n);
void stroke_get_stats(stroke_stats_t *st);

#endif