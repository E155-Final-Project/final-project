// main.c
// E155 final project MCU: read the trackpad, classify the drawing on the FPGA,
// and show it all on a serial terminal.

#include <stdint.h>
#include <string.h>

#include "STM32L432KC.h"
#include "pins.h"
#include "IQS5xx.h"

#include "classes.h"
#include "fpga_link.h"
#include "mcu_tests.h"
#include "rasterize.h"
#include "serial_display.h"
#include "smoke_vectors.h"
#include "stroke.h"

#define PRINT_MS       50       // redraw the terminal at most this often
#define RATE_MS        1000     // window for the per-second rates
#define RDY_TIMEOUT_MS 500      // longest wait for the trackpad's next frame
#define RETRY_MS       100      // wait before retrying a trackpad that won't start
#define TEXT_MAX       60       // finished characters kept, oldest dropped

static void board_init(void)
{
    configureClock();                               // 80 MHz
    systickInit();                                  // 1 kHz tick + cycle counter
    initUSART(USART2_ID, UART_BAUD);                // ST-Link virtual COM port
    uart_puts("\r\n\r\n=== E155 final project MCU ===\r\n");

    initSPI(/*br=*/3, /*cpol=*/0, /*cpha=*/0);      // SPI1 mode 0, 5 MHz
    fpga_link_init();
    extiInit();                                     // FPGA done interrupt
}

int main(void)
{
    board_init();
    int smoke_pass = test_fpga_link();              // loads the weights, then checks the smoke images

    int16_t  delta[IQS5XX_MAX_TX][IQS5XX_MAX_RX];
    uint8_t  n_rx = 0, n_tx = 0, fingers = 0;
    uint16_t x = 0, y = 0, bm_points = 0;
    static uint64_t bm[BITMAP_WORDS];
    uint16_t counts[NUM_CLASSES] = {0};
    const char *bm_label = "(draw something)", *pred_status = "idle";
    char     pred = '-', text[TEXT_MAX + 1] = "";
    int      text_len = 0, bm_dirty = 1, err = 1;
    uint32_t frames = 0, fps = 0, fps_n = 0, term_fps = 0, term_n = 0, cls_per_s = 0, cls_n = 0, cls_us = 0;
    uint32_t fps_t0 = millis(), last_print = 0, bm_drawn_at = 0;

    bitmap_clear(bm);
    stroke_reset();

    for (;;) {
        // 1. Trackpad: keep trying to start it, then read one frame
        if (err) {
            if ((err = iqs5xx_init())) {
                uart_puts("trackpad init failed, err="); uart_print_u32((uint32_t)err); uart_puts("\r\n");
                delay_ms(RETRY_MS);
                continue;
            }
            iqs5xx_size(&n_rx, &n_tx);
            serial_display_begin(uart_putc);
        }
        if ((err = iqs5xx_wait_rdy(RDY_TIMEOUT_MS)) || (err = iqs5xx_read_delta(delta)) ||
            (err = iqs5xx_read_xy(&fingers, &x, &y)) || (err = iqs5xx_end_window())) {
            serial_display_end();
            uart_puts("trackpad read failed, err="); uart_print_u32((uint32_t)err); uart_puts("\r\n");
            continue;
        }
        frames++;
        fps_n++;
        uint32_t now = millis();

        // 2. Stroke capture. A finished character stays up until the next touch.
        touch_sample_t sample = { x, y, fingers > 0 };
        if (stroke_state() == STROKE_READY && sample.touching) {
            stroke_reset();
            bm_points = 0;
        }
        stroke_state_t prev = stroke_state();
        stroke_state_t st   = stroke_feed(&sample, now);
        stroke_stats_t ss;
        stroke_get_stats(&ss);

        // 3. Classify every new image: live while drawing, final when the character ends
        int final = (st == STROKE_READY && prev != STROKE_READY);
        int live  = (st == STROKE_CAPTURING || st == STROKE_PENDING) && ss.n_points != bm_points;
        if (final || live) {
            const stroke_pt_t *pts;
            uint16_t n;
            stroke_get(&pts, &n);
            if (rasterize(pts, n, bm, NULL) != 0) bitmap_clear(bm);
            bm_points = ss.n_points;
            bm_label  = final ? "final" : "live";
            bm_dirty  = 1;

            uint32_t c0  = cycles();
            uint8_t  cls = fpga_classify(bm, counts, final);
            cls_us = (cycles() - c0) / CYCLES_PER_US;
            cls_n++;
            pred = class_char(cls);                 // '?' if nothing came back
            pred_status = (cls == FPGA_NO_CLASS) ? "no class" : "ok";
            if (cls == FPGA_NO_CLASS) memset(counts, 0, sizeof counts);     // empty graph
            if (final) {
                if (text_len == TEXT_MAX) memmove(text, text + 1, --text_len);
                text[text_len++] = pred;
                text[text_len] = '\0';
            }
        }

        // 4. UART: update the rates once a second, redraw every PRINT_MS
        if (now - fps_t0 >= RATE_MS) {
            fps       = fps_n  * RATE_MS / (now - fps_t0);
            term_fps  = term_n * RATE_MS / (now - fps_t0);
            cls_per_s = cls_n  * RATE_MS / (now - fps_t0);
            fps_n = term_n = cls_n = 0;
            fps_t0 = now;
        }
        if (now - last_print < PRINT_MS) continue;
        last_print = now;
        term_n++;
        if (now - bm_drawn_at >= RATE_MS) bm_dirty = 1;     // catches a terminal opened late

        serial_frame_t f = {
            .delta = &delta[0][0], .stride = IQS5XX_MAX_RX, .n_rx = n_rx, .n_tx = n_tx,
            .frame = frames, .i2c_fps = fps, .term_fps = term_fps,
            .state = st, .fingers = fingers, .x = x, .y = y, .stats = ss,
            .smoke_pass = smoke_pass, .smoke_total = SMOKE_N,
            .pred = pred, .pred_status = pred_status,
            .cls_per_s = cls_per_s, .cls_us = cls_us, .text = text,
            .bm = bm, .bm_label = bm_label, .draw_bm = bm_dirty, .counts = counts,
        };
        serial_display_frame(&f);
        if (bm_dirty) {
            bm_dirty = 0;
            bm_drawn_at = now;
        }
    }
}
