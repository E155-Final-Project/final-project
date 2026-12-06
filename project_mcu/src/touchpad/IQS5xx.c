// IQS5xx.c
// I2C driver for the IQS550 trackpad. Each frame: wait for RDY, read, end the window.

#include <stdint.h>
#include "IQS5xx.h"
#include "STM32L432KC_I2C.h"
#include "STM32L432KC_GPIO.h"
#include "STM32L432KC_SYSTICK.h"
#include "pins.h"

#define END_WINDOW_TIMEOUT_MS 10
#define DELTA_BYTES           (2 * IQS5XX_MAX_RX * IQS5XX_MAX_TX)   // 300
#define DELTA_CHUNK           (DELTA_BYTES / 2)                       // the I2C driver tops out at 255 bytes
#define XY_BYTES              9     // NoOfFingers through finger 1's AbsoluteY

// Pad size, read from TotalRx/TotalTx during init
static uint8_t pad_rx = IQS5XX_MAX_RX, pad_tx = IQS5XX_MAX_TX;

int iqs5xx_read(uint16_t address, uint8_t *data, uint16_t n)
{
    uint8_t addr_bytes[2] = { (uint8_t)(address >> 8), (uint8_t)address };
    return i2cWriteRead(IQS5XX_ADDR, addr_bytes, 2, data, n);
}

int iqs5xx_write(uint16_t address, uint16_t data)
{
    uint8_t bytes[4] = {
        (uint8_t)(address >> 8), (uint8_t)address,
        (uint8_t)(data >> 8),    (uint8_t)data
    };
    return i2cWrite(IQS5XX_ADDR, bytes, 4);
}

int iqs5xx_wait_rdy(uint32_t timeout_ms)
{
    uint32_t start = millis();
    while (!digitalRead(PIN_I2C_RDY)) {
        if (millis() - start >= timeout_ms) return I2C_ERR_TIMEOUT;
    }
    return I2C_OK;
}

int iqs5xx_end_window(void)
{
    uint8_t end[3] = { END_WINDOW >> 8, END_WINDOW & 0xFF, 0x00 };
    int err = i2cWrite(IQS5XX_ADDR, end, 3);
    if (err) return err;

    // RDY lags the STOP. Without this wait a fast caller sees the old RDY still
    // high, talks outside a window, and the chip holds SCL for a whole scan.
    uint32_t start = millis();
    while (digitalRead(PIN_I2C_RDY)) {
        if (millis() - start >= END_WINDOW_TIMEOUT_MS) return I2C_ERR_TIMEOUT;
    }
    return I2C_OK;
}

void iqs5xx_size(uint8_t *n_rx, uint8_t *n_tx)
{
    *n_rx = pad_rx;
    *n_tx = pad_tx;
}

int iqs5xx_read_delta(int16_t delta[IQS5XX_MAX_TX][IQS5XX_MAX_RX])
{
    uint8_t raw[DELTA_BYTES];
    int err;
    if ((err = iqs5xx_read(Delta_adr, raw, DELTA_CHUNK))) return err;
    if ((err = iqs5xx_read(Delta_adr + DELTA_CHUNK, &raw[DELTA_CHUNK], DELTA_CHUNK))) return err;

    // The chip lays channels out on the full 10-wide grid, high byte first
    for (uint8_t tx = 0; tx < pad_tx; tx++) {
        for (uint8_t rx = 0; rx < pad_rx; rx++) {
            uint16_t i = tx * IQS5XX_MAX_RX + rx;
            delta[tx][rx] = (int16_t)((raw[2 * i] << 8) | raw[2 * i + 1]);
        }
    }
    return I2C_OK;
}

int iqs5xx_read_xy(uint8_t *fingers, uint16_t *x, uint16_t *y)
{
    uint8_t b[XY_BYTES];
    int err = iqs5xx_read(NoOfFingers_adr, b, sizeof b);
    if (err) return err;

    const int xi = AbsoluteX_adr - NoOfFingers_adr, yi = AbsoluteY_adr - NoOfFingers_adr;
    *fingers = b[0];
    *x = (uint16_t)((b[xi] << 8) | b[xi + 1]);
    *y = (uint16_t)((b[yi] << 8) | b[yi + 1]);
    return I2C_OK;
}

void iqs5xx_reset(void)
{
    digitalWrite(PIN_I2C_NRST, PIO_LOW);
    delay_ms(1);
    digitalWrite(PIN_I2C_NRST, PIO_HIGH);       // open-drain: the pull-up takes it high
}

int iqs5xx_init(void)
{
    i2cInit(PIN_I2C_SCL, PIN_I2C_SDA);

    // RDY gets a pull-down so a chip that's still booting can't look ready
    gpioEnable(gpioPinToPort(PIN_I2C_RDY));
    pinMode(PIN_I2C_RDY, GPIO_INPUT);
    pinResistor(PIN_I2C_RDY, GPIO_PULL_DOWN);

    // NRST is open-drain. Drive it high before making it an output so it never glitches low.
    gpioEnable(gpioPinToPort(PIN_I2C_NRST));
    digitalWrite(PIN_I2C_NRST, PIO_HIGH);
    pinOutputType(PIN_I2C_NRST, GPIO_OPEN_DRAIN);
    pinResistor(PIN_I2C_NRST, GPIO_PULL_UP);
    pinMode(PIN_I2C_NRST, GPIO_OUTPUT);
    iqs5xx_reset();

    int err;
    if ((err = iqs5xx_wait_rdy(IQS5XX_BOOT_TIMEOUT_MS))) return err;

    // Pad size; keep the 10 x 15 maximum if the chip reports something odd
    uint8_t dims[2];
    if ((err = iqs5xx_read(TotalRx_adr, dims, 2))) return err;
    if (dims[0] && dims[0] <= IQS5XX_MAX_RX && dims[1] && dims[1] <= IQS5XX_MAX_TX) {
        pad_rx = dims[0];
        pad_tx = dims[1];
    }

    // Stay in Active mode, scan every 1 ms, no gestures
    if ((err = iqs5xx_write(SystemControl0_adr, ACK_RESET << 8))) return err;
    if ((err = iqs5xx_write(ActiveRR_adr, 1))) return err;
    if ((err = iqs5xx_write(SFGestureEnable_adr, 0))) return err;
    if ((err = iqs5xx_write(DefaultReadAdr_adr, GestureEvents0_adr))) return err;

    // Manual mode control, setup done, and event mode off so a window opens after every scan
    uint8_t cfg[2];
    if ((err = iqs5xx_read(SystemConfig0_adr, cfg, 2))) return err;
    cfg[0] |= MANUAL_CONTROL | SETUP_COMPLETE;
    cfg[1] &= ~EVENT_MODE;
    if ((err = iqs5xx_write(SystemConfig0_adr, (cfg[0] << 8) | cfg[1]))) return err;

    return iqs5xx_end_window();
}
