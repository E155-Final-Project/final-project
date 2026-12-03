// STM32L432KC_I2C.h
// I2C1 master driver, open-drain, 400 kHz (needs external pull-ups).
// Returns an error code if the transaction doesn't complete.
//
// Written for the E155 final project by Haspard Murphy and Pierce Clark.
// Register references: RM0394 Chapter 39 (I2C).

#ifndef STM32L4_I2C_H
#define STM32L4_I2C_H

#include <stdint.h>

/* Return codes for the blocking transfer functions. */
#define I2C_OK          0
#define I2C_ERR_NACK    1       // peripheral reported a NACK during AF
#define I2C_ERR_TIMEOUT 2       // a wait loop hit its budget
#define I2C_ERR_BUS     3       // BERR or ARLO on the bus

/* Enable and reset I2C1, configure the SCL/SDA pins (e.g. PIN_I2C_SCL /
 * PIN_I2C_SDA) as AF4 open-drain, and load TIMINGR for 80 MHz PCLK1. */
void i2cInit(int I2C_SCL_PIN, int I2C_SDA_PIN);

/* Turn the per-failure "[i2c] ..." UART log on (1, default) or off (0).
 * Only has an effect when I2C_DEBUG is 1 in the driver. */
void i2cSetDebug(int on);

/* Write n bytes to a 7-bit address. */
int i2cWrite(uint8_t addr7, const uint8_t * data, uint16_t n);

/* Read n bytes from a 7-bit address. */
int i2cRead(uint8_t addr7, uint8_t * data, uint16_t n);

/* Write wn bytes then (with repeated start) read rn bytes. */
int i2cWriteRead(uint8_t addr7,
                 const uint8_t * wdata, uint16_t wn,
                 uint8_t * rdata, uint16_t rn);

#endif // STM32L4_I2C_H
