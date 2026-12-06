// serial_display.c
// Draws the live view with ANSI cursor moves, so the screen never scrolls.

#include <string.h>
#include "serial_display.h"

#define DELTA_LOW  100      // touchpad: '.' below, 'o' up to DELTA_HIGH, '#' above
#define DELTA_HIGH 500

// Layout (1-based rows/cols). Placed with cursor moves only, so it never scrolls.
#define ROW_PANES  7        // rows 1-4: status lines, 6: labels, 7-22: panes
#define COL_GLYPH  30
#define COL_BM     44
#define BM_ROWS    (BITMAP_WIDTH / 2)

static char_out_function out;

static void put_str(const char *s)
{
    while (*s) out(*s++);
}

static void put_u32(uint32_t v)
{
    char buf[10];
    int i = 0;
    do { buf[i++] = (char)('0' + v % 10); v /= 10; } while (v);
    while (i) out(buf[--i]);
}

// s padded with spaces to width, to overwrite a longer old value
static void put_padded(const char *s, int width)
{
    while (*s && width > 0) { out(*s++); width--; }
    while (width-- > 0) out(' ');
}

static void cursor_to(unsigned row, unsigned col)
{
    put_str("\x1b["); put_u32(row); out(';'); put_u32(col); out('H');
}

// 5x7 glyphs for FONT_CHARS, top row first, bit 4 = leftmost dot
static const char FONT_CHARS[] = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabdefghnqrt?-";
static const uint8_t FONT[][7] = {
    {0x0E,0x11,0x13,0x15,0x19,0x11,0x0E}, {0x04,0x0C,0x04,0x04,0x04,0x04,0x0E},
    {0x0E,0x11,0x01,0x02,0x04,0x08,0x1F}, {0x1F,0x02,0x04,0x02,0x01,0x11,0x0E},
    {0x02,0x06,0x0A,0x12,0x1F,0x02,0x02}, {0x1F,0x10,0x1E,0x01,0x01,0x11,0x0E},
    {0x06,0x08,0x10,0x1E,0x11,0x11,0x0E}, {0x1F,0x01,0x02,0x04,0x08,0x08,0x08},
    {0x0E,0x11,0x11,0x0E,0x11,0x11,0x0E}, {0x0E,0x11,0x11,0x0F,0x01,0x02,0x0C},
    {0x0E,0x11,0x11,0x11,0x1F,0x11,0x11}, {0x1E,0x11,0x11,0x1E,0x11,0x11,0x1E},
    {0x0E,0x11,0x10,0x10,0x10,0x11,0x0E}, {0x1C,0x12,0x11,0x11,0x11,0x12,0x1C},
    {0x1F,0x10,0x10,0x1E,0x10,0x10,0x1F}, {0x1F,0x10,0x10,0x1E,0x10,0x10,0x10},
    {0x0E,0x11,0x10,0x17,0x11,0x11,0x0F}, {0x11,0x11,0x11,0x1F,0x11,0x11,0x11},
    {0x0E,0x04,0x04,0x04,0x04,0x04,0x0E}, {0x07,0x02,0x02,0x02,0x02,0x12,0x0C},
    {0x11,0x12,0x14,0x18,0x14,0x12,0x11}, {0x10,0x10,0x10,0x10,0x10,0x10,0x1F},
    {0x11,0x1B,0x15,0x15,0x11,0x11,0x11}, {0x11,0x11,0x19,0x15,0x13,0x11,0x11},
    {0x0E,0x11,0x11,0x11,0x11,0x11,0x0E}, {0x1E,0x11,0x11,0x1E,0x10,0x10,0x10},
    {0x0E,0x11,0x11,0x11,0x15,0x12,0x0D}, {0x1E,0x11,0x11,0x1E,0x14,0x12,0x11},
    {0x0F,0x10,0x10,0x0E,0x01,0x01,0x1E}, {0x1F,0x04,0x04,0x04,0x04,0x04,0x04},
    {0x11,0x11,0x11,0x11,0x11,0x11,0x0E}, {0x11,0x11,0x11,0x11,0x11,0x0A,0x04},
    {0x11,0x11,0x11,0x15,0x15,0x15,0x0A}, {0x11,0x11,0x0A,0x04,0x0A,0x11,0x11},
    {0x11,0x11,0x11,0x0A,0x04,0x04,0x04}, {0x1F,0x01,0x02,0x04,0x08,0x10,0x1F},
    {0x00,0x00,0x0E,0x01,0x0F,0x11,0x0F}, {0x10,0x10,0x16,0x19,0x11,0x11,0x1E},
    {0x01,0x01,0x0D,0x13,0x11,0x11,0x0F}, {0x00,0x00,0x0E,0x11,0x1F,0x10,0x0E},
    {0x06,0x09,0x08,0x1C,0x08,0x08,0x08}, {0x00,0x0F,0x11,0x11,0x0F,0x01,0x0E},
    {0x10,0x10,0x16,0x19,0x11,0x11,0x11}, {0x00,0x00,0x16,0x19,0x11,0x11,0x11},
    {0x00,0x00,0x0D,0x13,0x0F,0x01,0x01}, {0x00,0x00,0x16,0x19,0x10,0x10,0x10},
    {0x08,0x08,0x1C,0x08,0x08,0x09,0x06}, {0x0E,0x11,0x01,0x02,0x04,0x00,0x04},
    {0x00,0x00,0x00,0x1F,0x00,0x00,0x00},
};

static const char *const STATE[] = { "IDLE", "CAPTURING", "PENDING", "READY" };

void serial_display_begin(char_out_function o)
{
    out = o;
    put_str("\x1b[2J\x1b[?25l");
}

void serial_display_end(void)
{
    cursor_to(ROW_PANES + BM_ROWS + 2, 1);
    put_str("\x1b[?25h");
}

void serial_display_frame(const serial_frame_t *f)
{
    put_str("\x1b[?25l");       // every frame, for a monitor opened after begin()

    // status lines; \x1b[K clears leftover characters
    cursor_to(1, 1);
    put_str("frame ");      put_u32(f->frame);
    put_str("  i2c fps ");  put_u32(f->i2c_fps);
    put_str("  term fps "); put_u32(f->term_fps);
    put_str("  Rx ");       put_u32(f->n_rx);
    put_str(" x Tx ");      put_u32(f->n_tx);       put_str("\x1b[K");

    cursor_to(2, 1);
    put_str("stroke ");     put_str(STATE[f->state]);
    put_str("  fingers ");  put_u32(f->fingers);
    if (f->fingers) { put_str("  x "); put_u32(f->x); put_str(" y "); put_u32(f->y); }
    put_str("  pts ");      put_u32(f->stats.n_points);
    put_str(" strokes ");   put_u32(f->stats.n_strokes);
    if (f->stats.overflow) put_str("  OVERFLOW");
    put_str("\x1b[K");

    cursor_to(3, 1);
    put_str("fpga  smoke ");
    if (f->smoke_pass < 0) put_str("-");
    else { put_u32((uint32_t)f->smoke_pass); out('/'); put_u32((uint32_t)f->smoke_total); }
    put_str("  live ");     out(f->pred);
    put_str("  ");          put_str(f->pred_status);
    put_str("  ");          put_u32(f->cls_per_s);  put_str(" cls/s  ");
    put_u32(f->cls_us);     put_str(" us\x1b[K");

    cursor_to(4, 1);
    put_str("text  > ");    put_str(f->text);       put_str("_\x1b[K");

    // touchpad: Tx x Rx grid turned to match the pad
    cursor_to(ROW_PANES - 1, 1);
    put_padded("touchpad (. o #)", COL_GLYPH - 1);
    for (int i = 0, rx = f->n_rx - 1; rx >= 0; rx--, i++) {
        cursor_to(ROW_PANES + i, 1);
        for (int tx = f->n_tx - 1; tx >= 0; tx--) {
            int16_t d = f->delta[tx * f->stride + rx];
            out(d > DELTA_HIGH ? '#' : d >= DELTA_LOW ? 'o' : '.');
            out(' ');
        }
    }

    // predicted character, 2 columns per dot
    char label[] = "pred x";
    label[5] = f->pred;
    cursor_to(ROW_PANES - 1, COL_GLYPH);
    put_padded(label, COL_BM - COL_GLYPH);
    const char *p = f->pred ? strchr(FONT_CHARS, f->pred) : NULL;
    const uint8_t *g = FONT[p ? p - FONT_CHARS : (int)sizeof FONT_CHARS - 3];   // unknown: '?'
    for (int r = 0; r < 7; r++) {
        cursor_to(ROW_PANES + 1 + r, COL_GLYPH);
        for (int b = 4; b >= 0; b--) put_str((g[r] >> b) & 1 ? "##" : "  ");
    }

    // 28x28 image in a box, 2 pixel rows per line: both '#', top '"', bottom '.'
    if (!f->draw_bm) return;
    cursor_to(ROW_PANES - 1, COL_BM);
    put_str("28x28 ");
    put_padded(f->bm_label, BITMAP_HEIGHT - 4);
    for (int i = -1; i <= BM_ROWS; i++) {
        cursor_to(ROW_PANES + 1 + i, COL_BM);
        if (i < 0 || i == BM_ROWS) {
            out('+'); for (int c = 0; c < BITMAP_HEIGHT; c++) out('-'); out('+');
            continue;
        }
        out('|');
        for (int c = 0; c < BITMAP_HEIGHT; c++) {
            int top = bitmap_get(f->bm, 2 * i, c), bot = bitmap_get(f->bm, 2 * i + 1, c);
            out(top && bot ? '#' : top ? '"' : bot ? '.' : ' ');
        }
        out('|');
    }
}

void bitmap_print(const uint64_t bm[BITMAP_WORDS], char_out_function o)
{
    for (int r = 0; r < BITMAP_HEIGHT; r++) {
        for (int c = 0; c < BITMAP_WIDTH; c++) {
            if (bitmap_get(bm, r, c)) { o((char)0xE2); o((char)0x96); o((char)0x88); }   // UTF-8 full block
            else o('.');
        }
        o('\r');
        o('\n');
    }
}
