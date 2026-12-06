// mcu_tests.h
// On-board checks. Each prints its results over USART2.

#ifndef MCU_TESTS_H
#define MCU_TESTS_H

/* Load the BNN weights and classify the smoke images over SPI.
 * Returns how many passed, -1 without PIN_FPGA_DONE. */
int  test_fpga_link(void);

/* Rasterize the built-in 'a' stroke and print the bitmap. */
void test_raster_print(void);

/* Probe I2C addresses 0x08..0x77 and print the ones that ACK. */
void test_i2c_scan(void);

#endif
