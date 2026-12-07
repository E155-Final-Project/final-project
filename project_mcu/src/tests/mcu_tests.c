// mcu_tests.c
// On-board checks that print their results over the UART.

#include <stdint.h>

#include "STM32L432KC.h"
#include "pins.h"
#include "IQS5xx.h"
#include "mcu_tests.h"

#include "bitmap.h"
#include "classes.h"
#include "fpga_link.h"
#include "rasterize.h"
#include "serial_display.h"
#include "smoke_vectors.h"
#include "strokes_mcu.h"

#define FPGA_BOOT_MS   500      // FPGA_A needs this long to load its bitstream from flash
#define I2C_ADDR_FIRST 0x08     // 7-bit addresses that aren't reserved
#define I2C_ADDR_LAST  0x77

// These print with the uart_* helpers because this build's snprintf ignores
// field widths ("%2d" comes out as "d").

#ifdef PIN_FPGA_DONE
int test_fpga_link(void)
{
    delay_ms(FPGA_BOOT_MS);

    uint32_t t0 = millis();
    fpga_load_weights();
    uart_puts("\r\nweights: "); uart_print_u32(millis() - t0); uart_puts(" ms\r\n");

    int pass = 0;
    for (int n = 0; n < SMOKE_N; n++) {
        uint16_t counts[NUM_CLASSES];
        uint8_t cls = fpga_classify(SMOKE_IMAGES[n], counts, 0);
        int ok = (cls == SMOKE_EXPECTED[n]);
        pass += ok;
        uart_puts("img ");     uart_print_u32((uint32_t)n);
        uart_puts(": got ");   uart_putc(class_char(cls));
        uart_puts(" (");       uart_print_u32(cls);
        uart_puts(")  want "); uart_putc(class_char(SMOKE_EXPECTED[n]));
        uart_puts("  ");       uart_puts(ok ? "ok" : "MISMATCH");
        uart_puts("\r\n");
    }
    uart_puts("smoke over SPI: "); uart_print_u32((uint32_t)pass);
    uart_putc('/');                uart_print_u32(SMOKE_N); uart_puts("\r\n");
    return pass;
}
#else
int test_fpga_link(void)
{
    uart_puts("[test] FPGA link test skipped: PIN_FPGA_DONE is disabled in pins.h\r\n");
    return -1;
}
#endif

void test_raster_print(void)
{
    uart_puts("\r\n-- rasterize the letter 'a' --\r\n");

    uint64_t bm[BITMAP_WORDS];
    rast_stats_t stats;
    int rc = rasterize(STROKE_A, STROKE_A_N, bm, &stats);
    uart_puts("rasterize rc="); uart_print_u32((uint32_t)rc);
    uart_puts(" ink=");         uart_print_u32((uint32_t)stats.ink);
    uart_puts(" rows=");        uart_print_u32((uint32_t)stats.box_rows);
    uart_puts(" cols=");        uart_print_u32((uint32_t)stats.box_cols);
    uart_puts("\r\n");

    bitmap_print(bm, uart_putc);
    uart_puts("-- end bitmap --\r\n\r\n");
}

void test_i2c_scan(void)
{
    // An idle bus reads SCL=1 SDA=1; a 0 means a short or a device holding the line
    uart_puts("-- I2C scan --  SCL="); uart_print_u32((uint32_t)digitalRead(PIN_I2C_SCL));
    uart_puts(" SDA=");  uart_print_u32((uint32_t)digitalRead(PIN_I2C_SDA));
    uart_puts(" RDY=");  uart_print_u32((uint32_t)digitalRead(PIN_I2C_RDY));
    uart_puts(" NRST="); uart_print_u32((uint32_t)digitalRead(PIN_I2C_NRST));
    uart_puts("\r\n");

    int found = 0;
    i2cSetDebug(0);                     // empty addresses NACK; no need to log each one
    for (uint8_t a = I2C_ADDR_FIRST; a <= I2C_ADDR_LAST; a++) {
        int err = i2cWrite(a, 0, 0);    // address only: an ACK means something is there
        if (err == I2C_OK) {
            uart_puts("  ACK @ 0x"); uart_print_hex8(a);
            if (a == IQS5XX_ADDR) uart_puts(" (IQS5xx)");
            uart_puts("\r\n");
            found++;
        } else if (a == IQS5XX_ADDR) {
            uart_puts("  IQS5xx @ 0x"); uart_print_hex8(a);
            uart_puts(" no ACK, err="); uart_print_u32((uint32_t)err); uart_puts("\r\n");
        }
    }
    i2cSetDebug(1);
    uart_puts("-- scan done, found="); uart_print_u32((uint32_t)found);
    uart_puts(" --\r\n\r\n");
}
