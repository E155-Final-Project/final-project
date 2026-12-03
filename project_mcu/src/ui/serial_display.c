#include "serial_display.h"

#define DELTA_LOW     100   // below: off '.'
#define DELTA_HIGH    500   // LOW..HIGH: low 'o', above HIGH: high '#'
#define DELTA_REDRAW  1     // 1 = redraw in place with ANSI codes, 0 = scroll each frame

static char_out_function out;

static void put_str(const char * s) { while (*s) out(*s++); }

static void put_u32(uint32_t v) {
    char buf[10];
    int i = 0;
    do { buf[i++] = (char)('0' + v % 10); v /= 10; } while (v);
    while (i) out(buf[--i]);
}

void serial_display_begin(char_out_function o) {
    out = o;
    if (DELTA_REDRAW) put_str("\x1b[2J\x1b[?25l");   // clear screen, hide cursor
}

void serial_display_end(void) {
    if (DELTA_REDRAW) put_str("\x1b[?25h");          // show cursor
}

void serial_display_delta(const int16_t * delta, uint8_t stride,
                          uint8_t n_rx, uint8_t n_tx,
                          uint32_t frame, uint32_t i2c_fps, uint32_t term_fps) {
    // Hide the cursor every frame, not just in begin(): a monitor opened after
    // begin() never saw that, and its cursor would jump on each redraw.
    if (DELTA_REDRAW) put_str("\x1b[?25l\x1b[H");    // hide cursor, cursor home
    put_str("frame ");      put_u32(frame);
    put_str("  i2c fps ");  put_u32(i2c_fps);
    put_str("  term fps "); put_u32(term_fps);
    put_str("  Rx ");       put_u32(n_rx);
    put_str(" x Tx ");      put_u32(n_tx);
    put_str("  (. off  o low  # high)\x1b[K\r\n");   // ESC[K clears leftover digits

    // Raw Tx x Rx grid rotated 90 deg CCW then mirrored left-right to match the pad.
    for (int rx = n_rx - 1; rx >= 0; rx--) {
        for (int tx = n_tx - 1; tx >= 0; tx--) {
            int16_t d = delta[tx * stride + rx];
            out(d > DELTA_HIGH ? '#' : d >= DELTA_LOW ? 'o' : '.');
            out(' ');                                // spacing keeps it roughly square
        }
        put_str("\r\n");
    }
    if (!DELTA_REDRAW) put_str("\r\n");
}

static const char * state_name(stroke_state_t s) {
    switch (s) {
    case STROKE_IDLE:      return "IDLE";
    case STROKE_CAPTURING: return "CAPTURING";
    case STROKE_PENDING:   return "PENDING";
    case STROKE_READY:     return "READY";
    }
    return "?";
}

void serial_display_stroke(stroke_state_t state, uint8_t fingers,
                           uint16_t x, uint16_t y, const stroke_stats_t * st,
                           const uint64_t bm[BITMAP_WORDS], const char * label,
                           int draw_bm) {
    put_str("stroke ");     put_str(state_name(state));
    put_str("  fingers ");  put_u32(fingers);
    if (fingers) {
        put_str("  x ");    put_u32(x);
        put_str(" y ");     put_u32(y);
    }
    put_str("  pts ");      put_u32(st->n_points);
    put_str(" strokes ");   put_u32(st->n_strokes);
    if (st->overflow) put_str("  OVERFLOW");
    put_str("\x1b[K\r\n");                           // fields change width: clear the rest

    if (!draw_bm) return;                            // keep the bitmap already drawn
    put_str("28x28 ");      put_str(label);      put_str("\x1b[K\r\n");
    for (int r = 0; r < BITMAP_WIDTH; r++) {
        for (int c = 0; c < BITMAP_HEIGHT; c++) {
            put_str(bitmap_get(bm, r, c) ? "##" : ". ");
        }
        put_str("\r\n");
    }
    if (!DELTA_REDRAW) put_str("\r\n");
}
