#ifndef MCU_TESTS_H
#define MCU_TESTS_H

/* On-target tests. Each prints its results over USART2. */

/* Init the trackpad and stream an ASCII picture of its deltas. Only returns
 * on an I2C error (I2C_* code), after printing which stage failed. */
int  test_touchpad_stream(void);

/* Load the BNN weights and classify the smoke images over SPI (needs PIN_FPGA_DONE). */
void test_fpga_link(void);

/* Rasterize the built-in 'a' stroke and print the bitmap. */
void test_raster_print(void);

/* Probe I2C addresses 0x08..0x77 and print the ones that ACK. */
void test_i2c_scan(void);

#endif // MCU_TESTS_H
