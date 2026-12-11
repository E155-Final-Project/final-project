// STM32L432KC_I2C.h
// I2C1 master driver, open-drain, 400 kHz (needs external pull-ups).
//
// Usage: call configureClock() first (TIMINGR assumes PCLK1 = 80 MHz), then
// i2cInit() once. Every transfer blocks until its STOP and moves at most
// 255 bytes, the size of the NBYTES field.
//
// Written for the E155 final project by Haspard Murphy and Pierce Clark.
// Register references: RM0394 Chapter 39 (I2C).

#ifndef STM32L4_I2C_H
#define STM32L4_I2C_H

#include <stdint.h>

/* scl_pin and sda_pin are pins.h names like PIN_I2C_SCL. They become AF4
 * open-drain with the internal pull-ups on. */
void i2cInit(int scl_pin, int sda_pin);

/* addr7 is the 7-bit address, unshifted. */
void i2cWrite(uint8_t addr7, const uint8_t * data, uint16_t n);
void i2cRead(uint8_t addr7, uint8_t * data, uint16_t n);

/* Write and read joined by a repeated START, for "set the register pointer,
 * then read from it". */
void i2cWriteRead(uint8_t addr7,
                  const uint8_t * wdata, uint16_t wn,
                  uint8_t * rdata, uint16_t rn);

#endif // STM32L4_I2C_H
