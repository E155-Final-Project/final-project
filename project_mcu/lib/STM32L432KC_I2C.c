// STM32L432KC_I2C.c
// I2C1 master driver. Open-drain, blocking transfers.
// 400 kHz Fast mode; needs external 2.2-4.7k pull-ups on SCL and SDA.
//
// Written for the E155 final project by Haspard Murphy.
// TIMINGR derivation: RM0394 39.4.10, I2C spec UM10204 Table 10.
// VERIFY: against the STM32CubeMX I2C timing tool once hardware is in hand.

#include "STM32L432KC.h"
#include "STM32L432KC_I2C.h"
#include "STM32L432KC_GPIO.h"
#include "pins.h"

// 1 = ~100 kHz with a long data setup, for buses with only the internal
// ~40k pull-ups (slow edges). 0 = ~400 kHz Fast mode, needs 2.2-4.7k pull-ups.
#define I2C_SLOW 0

#define I2C_PRESC_VAL    0x7u    // prescaler = PRESC+1 = 8   -> t_PRESC = 8 / 80 MHz = 100 ns
#define I2C_SDADEL_VAL   0x2u    // data hold   =  SDADEL    * t_PRESC = 2 * 100 ns = 200 ns
#if I2C_SLOW
#define I2C_SCLDEL_VAL   0xFu    // data setup  = 16 * 100 ns = 1.6 us (room for a ~1 us rise)
#define I2C_SCLH_VAL     0x27u   // SCL high    = 40 * 100 ns = 4.0 us (Sm min 4.0 us)
#define I2C_SCLL_VAL     0x31u   // SCL low     = 50 * 100 ns = 5.0 us (Sm min 4.7 us)
                                 // period = 9.0 us -> ~110 kHz, ~100 kHz with sync/rise time
#else
// ~400 kHz Fast mode at f_I2CCLK = 80 MHz. Needs 2.2-4.7k pull-ups so the
// rise time stays under the 300 ns Fast-mode limit.
#define I2C_SCLDEL_VAL   0x3u    // data setup  = (SCLDEL+1) * t_PRESC = 4 * 100 ns = 400 ns  (>= t_r 300 + t_SU 100)
#define I2C_SCLH_VAL     0x07u   // SCL high    = (SCLH+1)   * t_PRESC = 8 * 100 ns = 0.8 us  (min 0.6 us)
#define I2C_SCLL_VAL     0x11u   // SCL low     = (SCLL+1)   * t_PRESC = 18 * 100 ns = 1.8 us (min 1.3 us)
                                 // period = 0.8 + 1.8 = 2.6 us -> ~385 kHz (~370 kHz with sync/rise time)
#endif

#define I2C1_TIMINGR_VAL  ( (I2C_PRESC_VAL  << I2C_TIMINGR_PRESC_Pos)  \
                          | (I2C_SCLDEL_VAL << I2C_TIMINGR_SCLDEL_Pos) \
                          | (I2C_SDADEL_VAL << I2C_TIMINGR_SDADEL_Pos) \
                          | (I2C_SCLH_VAL   << I2C_TIMINGR_SCLH_Pos)   \
                          | (I2C_SCLL_VAL   << I2C_TIMINGR_SCLL_Pos) )

#define I2C_TIMINGR_FIELDS_Msk ( I2C_TIMINGR_PRESC_Msk  | I2C_TIMINGR_SCLDEL_Msk \
                               | I2C_TIMINGR_SDADEL_Msk | I2C_TIMINGR_SCLH_Msk   \
                               | I2C_TIMINGR_SCLL_Msk )

/* Spin until the given I2C1->ISR flag is set. */
static void waitFor(uint32_t isr_flag) {
    while (!(I2C1->ISR & isr_flag));
}

/* Write CR2 in one go: SADD, NBYTES, extra bits (direction, AUTOEND), START. */
static void startTransfer(uint8_t addr7, uint16_t n, uint32_t extra_cr2) {
    uint32_t cr2 = ((uint32_t)addr7 << 1) & I2C_CR2_SADD_Msk;
    cr2 |= ((uint32_t)n << I2C_CR2_NBYTES_Pos) & I2C_CR2_NBYTES_Msk;
    cr2 |= extra_cr2 | I2C_CR2_START;
    I2C1->CR2 = cr2;
}

/* Feed n bytes to TXDR, one per TXIS. */
static void sendBytes(const uint8_t * data, uint16_t n) {
    for (uint16_t i = 0; i < n; i++) {
        waitFor(I2C_ISR_TXIS);
        I2C1->TXDR = data[i];
    }
}

/* Take n bytes from RXDR, one per RXNE. */
static void receiveBytes(uint8_t * data, uint16_t n) {
    for (uint16_t i = 0; i < n; i++) {
        waitFor(I2C_ISR_RXNE);
        data[i] = (uint8_t)I2C1->RXDR;
    }
}

/* Wait for the AUTOEND STOP and clear its flag for the next transfer. */
static void waitStop(void) {
    waitFor(I2C_ISR_STOPF);
    I2C1->ICR = I2C_ICR_STOPCF;
}

void i2cInit(int scl_pin, int sda_pin) {
    // GPIO port clock(s) for the chosen pins + I2C1 clock.
    gpioEnable(gpioPinToPort(scl_pin));
    gpioEnable(gpioPinToPort(sda_pin));
    RCC->APB1ENR1 |= RCC_APB1ENR1_I2C1EN;
    RCC->CCIPR &= ~RCC_CCIPR_I2C1SEL;   // I2C1SEL = 00 (PCLK1)

    // Pulse I2C1 reset
    RCC->APB1RSTR1 |=  RCC_APB1RSTR1_I2C1RST;
    RCC->APB1RSTR1 &= ~RCC_APB1RSTR1_I2C1RST;

    // SCL / SDA: open-drain, internal pull-up, AF4.
    pinOutputType(scl_pin, GPIO_OPEN_DRAIN);
    pinOutputType(sda_pin, GPIO_OPEN_DRAIN);
    pinResistor  (scl_pin, GPIO_PULL_UP);
    pinResistor  (sda_pin, GPIO_PULL_UP);
    pinAF        (scl_pin, I2C_AF);
    pinAF        (sda_pin, I2C_AF);
    pinMode      (scl_pin, GPIO_ALT);
    pinMode      (sda_pin, GPIO_ALT);

    // Initialization flow (RM0394 Figure 400)
    // Clear PE bit in I2C_CR1
    I2C1->CR1 &= ~(I2C_CR1_PE_Msk);

    // ANFOFF = 0 -> analog noise filter ON (the TIMINGR values assume it);
    // DNF = 0 -> digital filter off.
    I2C1->CR1 &= ~(I2C_CR1_ANFOFF_Msk | I2C_CR1_DNF_Msk);

    // Configure PRESC[3:0], SDADEL[3:0], SCLDEL[3:0], SCLH[7:0], SCLL in I2C_TIMINGR
    I2C1->TIMINGR = (I2C1->TIMINGR & ~I2C_TIMINGR_FIELDS_Msk) | I2C1_TIMINGR_VAL;

    // Configure NOSTRETCH in I2C_CR1
    I2C1->CR1 &= ~I2C_CR1_NOSTRETCH_Msk;    // NOSTRETCH must be cleared in master mode

    // Set PE bit in I2C_CR1
    I2C1->CR1 |= I2C_CR1_PE_Msk;
}

void i2cWrite(uint8_t addr7, const uint8_t * data, uint16_t n) {
    startTransfer(addr7, n, I2C_CR2_AUTOEND);
    sendBytes(data, n);
    waitStop();
}

void i2cRead(uint8_t addr7, uint8_t * data, uint16_t n) {
    startTransfer(addr7, n, I2C_CR2_RD_WRN | I2C_CR2_AUTOEND);
    receiveBytes(data, n);
    waitStop();
}

void i2cWriteRead(uint8_t addr7,
                  const uint8_t * wdata, uint16_t wn,
                  uint8_t * rdata, uint16_t rn) {
    // Phase 1: write without AUTOEND, so the bus stays ours for a repeated START.
    startTransfer(addr7, wn, 0);
    sendBytes(wdata, wn);
    waitFor(I2C_ISR_TC);

    // Phase 2: repeated START for the read, STOP at the end.
    startTransfer(addr7, rn, I2C_CR2_RD_WRN | I2C_CR2_AUTOEND);
    receiveBytes(rdata, rn);
    waitStop();
}
