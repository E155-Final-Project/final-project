#include <stdint.h>
#include <stdio.h>

#include "STM32L432KC.h"
#include "pins.h"
#include "IQS5xx.h"
#include "mcu_tests.h"

#include "bitmap.h"
#include "bitmap_print.h"
#include "classes.h"
#include "fpga_link.h"
#include "rasterize.h"
#include "serial_display.h"
#include "smoke_vectors.h"
#include "stroke.h"
#include "strokes_mcu.h"

// Print a picture at most every 50 ms (each takes ~16 ms at 250000 baud; frames wait meanwhile).
#define TOUCH_PRINT_MS 50

int test_touchpad_stream(void) {
    int16_t delta[IQS5xx_MAX_TX][IQS5xx_MAX_RX];
    uint8_t n_rx, n_tx;
    uint32_t frames = 0, last_print = 0;
    uint32_t fps = 0, fps_count = 0, term_fps = 0, term_count = 0, fps_t0;
    int err;

    // Stroke capture + 28x28 image. The image is redrawn only when it changes
    // (and once a second, for a monitor opened late): it is ~1.6 kB of UART.
    uint8_t  fingers = 0;
    uint16_t x = 0, y = 0;
    static uint64_t bm[BITMAP_WORDS];
    const char * bm_label = "(draw something)";
    int      bm_dirty = 1;
    uint16_t bm_points = 0;             // n_points the live image was made from
    uint32_t bm_drawn_at = 0;
    bitmap_clear(bm);
    stroke_reset();

    uart_puts("[test] init...\r\n");
    if ((err = init_IQS5xx())) {
        uart_puts("[test] init FAILED, err="); uart_print_u32((uint32_t)err); uart_puts("\r\n");
        return err;
    }
    size_IQS5xx(&n_rx, &n_tx);
    uart_puts("[test] init ok, streaming\r\n");
    serial_display_begin(uart_putc);
    fps_t0 = millis();

    for (;;) {
        const char * stage = "";
        if      ((err = wait_rdy_IQS5xx(500)))  stage = "wait RDY";
        else if ((err = read_delta_IQS5xx(delta))) stage = "read delta";
        else if ((err = read_xy_IQS5xx(&fingers, &x, &y))) stage = "read xy";
        else if ((err = end_window_IQS5xx()))  stage = "end window";
        if (err) {
            serial_display_end();
            uart_puts("[test] frame "); uart_print_u32(frames);
            uart_puts(" failed at "); uart_puts(stage);
            uart_puts(", err="); uart_print_u32((uint32_t)err); uart_puts("\r\n");
            return err;
        }
        frames++;
        fps_count++;

        uint32_t now = millis();

        // Stroke capture. READY holds the finished character (and its image)
        // on screen until the next touch, which starts a new character.
        touch_sample_t sample = { x, y, fingers > 0 };
        if (stroke_state() == STROKE_READY && sample.touching) stroke_reset();
        stroke_state_t prev = stroke_state();
        stroke_state_t st   = stroke_feed(&sample, now);
        stroke_stats_t ss;
        stroke_get_stats(&ss);

        const stroke_pt_t * pts;
        uint16_t n;
        if (st == STROKE_READY && prev != STROKE_READY) {
            stroke_get(&pts, &n);                       // final image of the character
            if (rasterize(pts, n, bm, NULL) != 0) bitmap_clear(bm);
            bm_label = "final";
            bm_dirty = 1;
        }

        // Rates over the last second: frames read (i2c) and pictures printed (term).
        if (now - fps_t0 >= 1000) {
            fps      = fps_count  * 1000 / (now - fps_t0);
            term_fps = term_count * 1000 / (now - fps_t0);
            fps_count = term_count = 0;
            fps_t0 = now;
        }
        if (now - last_print < TOUCH_PRINT_MS) continue;   // read every frame, print on a timer
        last_print = now;
        term_count++;

        // Live image while drawing, re-rasterized only when new points came in.
        if ((st == STROKE_CAPTURING || st == STROKE_PENDING) && ss.n_points != bm_points) {
            stroke_get(&pts, &n);
            if (rasterize(pts, n, bm, NULL) != 0) bitmap_clear(bm);
            bm_points = ss.n_points;
            bm_label = "live";
            bm_dirty = 1;
        }
        if (now - bm_drawn_at >= 1000) bm_dirty = 1;

        serial_display_delta(&delta[0][0], IQS5xx_MAX_RX, n_rx, n_tx, frames, fps, term_fps);
        serial_display_stroke(st, fingers, x, y, &ss, bm, bm_label, bm_dirty);
        if (bm_dirty) {
            bm_dirty = 0;
            bm_drawn_at = now;
        }
    }
}

#ifdef PIN_FPGA_DONE
void test_fpga_link(void) {
    char line[80];

    delay_ms(500);                      // let FPGA_A finish configuring from flash

    uint32_t t0 = millis();
    fpga_load_weights();
    snprintf(line, sizeof line, "\r\nweights: %lu ms\r\n", (unsigned long)(millis() - t0));
    uart_puts(line);

    int pass = 0;
    for (int n = 0; n < SMOKE_N; n++) {
        uint8_t cls = 0xEE;
        fpga_status_t s = fpga_classify(SMOKE_IMAGES[n], &cls);
        int ok = (s == FPGA_OK && cls == SMOKE_EXPECTED[n]);
        pass += ok;
        snprintf(line, sizeof line, "img %2d: %-24s got %c (%3u)  want %c  %s\r\n",
                 n, fpga_status_str(s),
                 class_char(cls), cls, class_char(SMOKE_EXPECTED[n]),
                 ok ? "ok" : "MISMATCH");
        uart_puts(line);
    }
    snprintf(line, sizeof line, "smoke over SPI: %d/16\r\n", pass);
    uart_puts(line);
}
#else
void test_fpga_link(void) {
    uart_puts("[test] FPGA link test skipped: PIN_FPGA_DONE is disabled in pins.h\r\n");
}
#endif // PIN_FPGA_DONE

void test_raster_print(void) {
    uart_puts("\r\n-- rasterize+bitmap_print self-test (letter 'a') --\r\n");

    uint64_t bm[BITMAP_WORDS];
    rast_stats_t stats;
    bitmap_clear(bm);

    int rc = rasterize(STROKE_A, STROKE_A_N, bm, &stats);
    uart_puts("rasterize rc="); uart_print_u32((uint32_t)rc);
    uart_puts(" ink=");         uart_print_u32((uint32_t)stats.ink);
    uart_puts(" rows=");        uart_print_u32((uint32_t)stats.box_rows);
    uart_puts(" cols=");        uart_print_u32((uint32_t)stats.box_cols);
    uart_puts("\r\n");

    bitmap_print(bm, uart_putc);
    uart_puts("-- end bitmap --\r\n\r\n");
}

void test_i2c_scan(void) {
    // Idle bus should read SCL=1 SDA=1. A 0 means a short or a device holding the line.
    uart_puts("-- I2C scan 0x08..0x77 --  SCL="); uart_print_u32((uint32_t)digitalRead(PIN_I2C_SCL));
    uart_puts(" SDA=");  uart_print_u32((uint32_t)digitalRead(PIN_I2C_SDA));
    uart_puts(" RDY=");  uart_print_u32((uint32_t)digitalRead(PIN_I2C_RDY));
    uart_puts(" NRST="); uart_print_u32((uint32_t)digitalRead(PIN_I2C_NRST));
    uart_puts("\r\n");

    int found = 0;
    i2cSetDebug(0);                     // a NACK per empty address is expected; don't log ~112 of them
    for (uint8_t a = 0x08; a <= 0x77; a++) {
        // Zero-byte write: address phase only. ACK = device present.
        int err = i2cWrite(a, 0, 0);
        if (err == I2C_OK) {
            uart_puts("  ACK @ 0x"); uart_print_hex8(a);
            if (a == IQS5xx_ADDR) uart_puts(" (IQS5xx)");
            uart_puts("\r\n");
            found++;
        } else if (a == IQS5xx_ADDR) {
            // 1 = NACK (nothing answered), 2 = timeout (SCL held low / clock stretch), 3 = bus error.
            uart_puts("  IQS5xx @ 0x"); uart_print_hex8(a);
            uart_puts(" no ACK, err="); uart_print_u32((uint32_t)err); uart_puts("\r\n");
        }
    }
    i2cSetDebug(1);
    uart_puts("-- scan done, found="); uart_print_u32((uint32_t)found);
    uart_puts(" --\r\n\r\n");
}
