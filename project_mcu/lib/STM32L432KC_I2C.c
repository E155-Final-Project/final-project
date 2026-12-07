// STM32L432KC_I2C.c
// I2C1 master driver. Open-drain, blocking transfers with timeouts.
// 400 kHz Fast mode; needs external 2.2-4.7k pull-ups on SCL and SDA.
//
// Written for the E155 final project by Haspard Murphy.
// TIMINGR derivation: RM0394 39.4.10, I2C spec UM10204 Table 10.
// VERIFY: against the STM32CubeMX I2C timing tool once hardware is in hand.

#include "STM32L432KC.h"
#include "STM32L432KC_I2C.h"
#include "STM32L432KC_GPIO.h"
#include "STM32L432KC_SYSTICK.h"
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

// Timeout for one whole transfer. A 150-byte read takes ~14 ms at 100 kHz.
#define I2C_TIMEOUT_MS      (I2C_SLOW ? 50u : 10u)

/* Return non-zero when the condition went true before the timeout.
 * Checks NACK/BERR/ARLO along the way and short-circuits. */
static int waitFor(uint32_t isr_mask, uint32_t deadline, int * err) {
    for (;;) {
        uint32_t isr = I2C1->ISR;
        if (isr & I2C_ISR_NACKF) { *err = I2C_ERR_NACK; return 0; }
        if (isr & (I2C_ISR_BERR | I2C_ISR_ARLO)) { *err = I2C_ERR_BUS; return 0; }
        if (isr & isr_mask) return 1;
        if ((int32_t)(millis() - deadline) >= 0) { *err = I2C_ERR_TIMEOUT; return 0; }
    }
}

/* Flush any stuck condition and return bus flags to a clean state. */
static void busCleanup(void) {
    I2C1->ICR = I2C_ICR_NACKCF | I2C_ICR_BERRCF | I2C_ICR_ARLOCF |
                I2C_ICR_STOPCF | I2C_ICR_ADDRCF;
    // STOP will re-release SCL/SDA. If a transfer is still half-live, issue one.
    if (I2C1->ISR & I2C_ISR_BUSY) {
        I2C1->CR2 |= I2C_CR2_STOP;
        uint32_t deadline = millis() + I2C_TIMEOUT_MS;
        while ((I2C1->ISR & I2C_ISR_BUSY) &&
               ((int32_t)(millis() - deadline) < 0));
        I2C1->ICR = I2C_ICR_STOPCF;
    }
}

void i2cInit(int I2C_SCL_PIN, int I2C_SDA_PIN) {
    // GPIO port clock(s) for the chosen pins + I2C1 clock.
    gpioEnable(gpioPinToPort(I2C_SCL_PIN));
    gpioEnable(gpioPinToPort(I2C_SDA_PIN));
    RCC->APB1ENR1 |= RCC_APB1ENR1_I2C1EN;
    RCC->CCIPR &= ~RCC_CCIPR_I2C1SEL; // I2C1SEL = 00 (PCLK1)

    // Pulse I2C1 reset 
    RCC->APB1RSTR1 |=  RCC_APB1RSTR1_I2C1RST;
    RCC->APB1RSTR1 &= ~RCC_APB1RSTR1_I2C1RST;

    // SCL / SDA: open-drain, internal pull-up, AF4. 
    pinOutputType(I2C_SCL_PIN, GPIO_OPEN_DRAIN);
    pinOutputType(I2C_SDA_PIN, GPIO_OPEN_DRAIN);
    pinResistor  (I2C_SCL_PIN, GPIO_PULL_UP);
    pinResistor  (I2C_SDA_PIN, GPIO_PULL_UP);
    pinAF        (I2C_SCL_PIN, I2C_AF);
    pinAF        (I2C_SDA_PIN, I2C_AF);
    pinMode      (I2C_SCL_PIN, GPIO_ALT);
    pinMode      (I2C_SDA_PIN, GPIO_ALT);

    // initialization flow (RM0394 Figure 400)
    // Clear PE bit in I2C_CR1
    I2C1->CR1 &= ~(I2C_CR1_PE_Msk);

    // ANFOFF = 0 -> analog noise filter ON (the TIMINGR values assume it);
    // DNF = 0 -> digital filter off.
    I2C1->CR1 &= ~(I2C_CR1_ANFOFF_Msk | I2C_CR1_DNF_Msk);

    // Configure PRESC[3:0], SDADEL[3:0], SCLDEL[3:0], SCLH[7:0], SCLL in I2C_TIMINGR
    I2C1->TIMINGR = (I2C1->TIMINGR & ~I2C_TIMINGR_FIELDS_Msk) | I2C1_TIMINGR_VAL;

    // Configure NOSTRETCH in I2C_CR1
    I2C1->CR1 &= ~I2C_CR1_NOSTRETCH_Msk; // Nostretch must be cleared in master mode

    // Set PE bit in I2C_CR1
    I2C1->CR1 |= I2C_CR1_PE_Msk;
    }


// 1 = print every failed transfer over UART: function, source line of the
// wait that failed, address, error code and I2C1->ISR at the moment it failed.
#define I2C_DEBUG 1

static int i2c_debug_on = 1;    // runtime switch, e.g. off during an address scan

void i2cSetDebug(int on) {
    i2c_debug_on = on;
}

/* Common error exit: report (if enabled), clear bus flags, pass err through. */
static int i2cFail(const char * fn, int line, uint8_t addr7, int err) {
#if I2C_DEBUG
    uint32_t isr = I2C1->ISR;
    if (i2c_debug_on) {
    uart_puts("[i2c] ");    uart_puts(fn);
    uart_puts(" line ");    uart_print_u32((uint32_t)line);
    uart_puts(" addr 0x");  uart_print_hex8(addr7);
    uart_puts(" err ");     uart_print_u32((uint32_t)err);
    uart_puts(" ISR 0x");
    for (int s = 24; s >= 0; s -= 8) uart_print_hex8((uint8_t)(isr >> s));
    uart_puts("\r\n");
    }
#else
    (void)fn; (void)line; (void)addr7;
#endif
    busCleanup();
    return err;
}
#define I2C_FAIL(err) return i2cFail(__func__, __LINE__, addr7, (err))

static int startTransfer(uint8_t addr7, uint16_t n, uint32_t extra_cr2) {
    // Write CR2 in one go: SADD, dir, NBYTES, optional AUTOEND/RELOAD, START.
    uint32_t cr2 = ((uint32_t)addr7 << 1) & I2C_CR2_SADD_Msk;
    cr2 |= ((uint32_t)n << I2C_CR2_NBYTES_Pos) & I2C_CR2_NBYTES_Msk;
    cr2 |= extra_cr2 | I2C_CR2_START;
    I2C1->CR2 = cr2;
    return I2C_OK;
}

int i2cWrite(uint8_t addr7, const uint8_t * data, uint16_t n) {
    int err = I2C_OK;
    uint32_t deadline = millis() + I2C_TIMEOUT_MS;
    busCleanup();

    startTransfer(addr7, n, (n > 0) ? I2C_CR2_AUTOEND : I2C_CR2_AUTOEND);

    for (uint16_t i = 0; i < n; i++) {
        if (!waitFor(I2C_ISR_TXIS, deadline, &err)) I2C_FAIL(err);
        I2C1->TXDR = data[i];
    }
    if (!waitFor(I2C_ISR_STOPF, deadline, &err)) I2C_FAIL(err);
    I2C1->ICR = I2C_ICR_STOPCF;
    return I2C_OK;
}

int i2cRead(uint8_t addr7, uint8_t * data, uint16_t n) {
    int err = I2C_OK;
    uint32_t deadline = millis() + I2C_TIMEOUT_MS;
    busCleanup();

    startTransfer(addr7, n, I2C_CR2_RD_WRN | I2C_CR2_AUTOEND);

    for (uint16_t i = 0; i < n; i++) {
        if (!waitFor(I2C_ISR_RXNE, deadline, &err)) I2C_FAIL(err);
        data[i] = (uint8_t)I2C1->RXDR;
    }
    if (!waitFor(I2C_ISR_STOPF, deadline, &err)) I2C_FAIL(err);
    I2C1->ICR = I2C_ICR_STOPCF;
    return I2C_OK;
}

int i2cWriteRead(uint8_t addr7,
                 const uint8_t * wdata, uint16_t wn,
                 uint8_t * rdata, uint16_t rn) {
    int err = I2C_OK;
    uint32_t deadline = millis() + I2C_TIMEOUT_MS;
    busCleanup();

    // Phase 1: write wn bytes WITHOUT auto-end -- we will issue a repeated START.
    startTransfer(addr7, wn, 0);
    for (uint16_t i = 0; i < wn; i++) {
        if (!waitFor(I2C_ISR_TXIS, deadline, &err)) I2C_FAIL(err);
        I2C1->TXDR = wdata[i];
    }
    // Wait for the transfer-complete flag before switching direction.
    if (!waitFor(I2C_ISR_TC, deadline, &err)) I2C_FAIL(err);

    // Phase 2: repeated START for the read.
    startTransfer(addr7, rn, I2C_CR2_RD_WRN | I2C_CR2_AUTOEND);
    for (uint16_t i = 0; i < rn; i++) {
        if (!waitFor(I2C_ISR_RXNE, deadline, &err)) I2C_FAIL(err);
        rdata[i] = (uint8_t)I2C1->RXDR;
    }
    if (!waitFor(I2C_ISR_STOPF, deadline, &err)) I2C_FAIL(err);
    I2C1->ICR = I2C_ICR_STOPCF;
    return I2C_OK;
}
