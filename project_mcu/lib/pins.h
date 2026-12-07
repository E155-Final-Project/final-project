// pins.h
// Every pin the firmware uses, in one place.

#ifndef PINS_H
#define PINS_H

#include "STM32L432KC_GPIO.h"   // PA0..PC15 integer IDs

// Leave PA13/PA14 (SWD) alone. Solder bridges short PB7/PB6 to PA5/PA6 (SPI),
// so never drive PB6/PB7 and leave header D4/D5 unconnected.

///////////////////////////////////////////////////////////////////////////////
// UART (ST-Link virtual COM port, 1 Mbaud 8N1)
///////////////////////////////////////////////////////////////////////////////
#define PIN_UART_TX     PA2     // USART2_TX, AF7      -- VERIFY: DS11451 Table 15
#define PIN_UART_RX     PA15    // USART2_RX, AF3      -- VERIFY: DS11451 Table 15
#define UART_BAUD       1000000  // 80 MHz / 1 MHz = 80, no error
#define UART_AF_TX      7
#define UART_AF_RX      3

///////////////////////////////////////////////////////////////////////////////
// SPI1 (master, Mode 0, ~5 MHz, full-duplex)
///////////////////////////////////////////////////////////////////////////////
#define PIN_SPI_SCK     PA5     // A4, SPI1_SCK,  AF5  -> FPGA pin 42   -- VERIFY: DS11451 Table 15
#define PIN_SPI_MISO    PA6     // A5, SPI1_MISO, AF5  <- FPGA pin 38   -- VERIFY
#define PIN_SPI_MOSI    PA7     // A6, SPI1_MOSI, AF5  -> FPGA pin 28   -- VERIFY
// #define PIN_SPI_CS      PA4     // Plain GPIO output ("load" / CS)
#define SPI_AF          5

///////////////////////////////////////////////////////////////////////////////
// I2C1 (master, open-drain)
///////////////////////////////////////////////////////////////////////////////
#define PIN_I2C_SCL     PA9     // D1, I2C1_SCL, AF4       -- VERIFY: DS11451 Table 15
#define PIN_I2C_SDA     PA10    // D0, I2C1_SDA, AF4       -- VERIFY
// Back on D2 (2026-12-02). D2 once read shorted to GND; D9 (PA8) is the fallback.
#define PIN_I2C_NRST    PA12    // D2, IQS5xx NRST (open-drain out, pull-up, active low)
#define PIN_I2C_RDY     PB0     // D3, IQS5xx RDY (input) -- takes PIN_FPGA_DONE's pin
#define I2C_AF          4

///////////////////////////////////////////////////////////////////////////////
// EXTI
///////////////////////////////////////////////////////////////////////////////
// DONE must be pin 0 of its port (EXTI0); the port can change here.
#define PIN_FPGA_DONE   PA0     // A0, EXTI0, rising edge, internal pull-down  <- FPGA pin 34

// FPGA link, all on the A header. SPI1 is PA5 SCK, PA6 MISO, PA7 MOSI.
#define PIN_FPGA_LOAD           PA4     // A3, BNN load, ACTIVE HIGH            -> FPGA pin 36
#define PIN_FPGA_LOAD_WEIGHTS   PA1     // A1, SPI words go to the weights SPRAM -> FPGA pin 43
#define PIN_FPGA_FINAL          PA3     // A2, finished character, show on FPGA_B -> FPGA pin 37

// O-scope probe 
#define PIN_LAT_PROBE           PA8     // D9, logic analyzer probe for end-to-end latency (high while final_char is high)

#endif // PINS_H
