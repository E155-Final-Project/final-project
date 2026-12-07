// fpga_link.c
// SPI link to the BNN on FPGA_A: load the weights once, then classify images.

#include "fpga_link.h"
#include "weights.h"
#include "pins.h"
#include "STM32L432KC_GPIO.h"
#include "STM32L432KC_SPI.h"
#include "STM32L432KC_SYSTICK.h"

#define DONE_TIMEOUT_MS   5u    // one inference is ~0.35 ms
#define WEIGHTS_SETTLE_MS 2u    // >= 1 ms for the last weight word to reach SPRAM
#define COUNT_BITS        10    // each class count is 10 bits (max 512)
#define COUNT_MASK        ((1u << COUNT_BITS) - 1)

static volatile int done_flag;

void fpga_link_init(void)
{
    gpioEnable(GPIO_PORT_A);
    pinMode(PIN_FPGA_LOAD, GPIO_OUTPUT);
    pinMode(PIN_FPGA_LOAD_WEIGHTS, GPIO_OUTPUT);
    pinMode(PIN_FPGA_FINAL, GPIO_OUTPUT);
    pinMode(PIN_LAT_PROBE, GPIO_OUTPUT);
    digitalWrite(PIN_FPGA_LOAD, PIO_LOW);
    digitalWrite(PIN_FPGA_LOAD_WEIGHTS, PIO_LOW);
    digitalWrite(PIN_FPGA_FINAL, PIO_LOW);
    digitalWrite(PIN_LAT_PROBE, PIO_LOW);
    done_flag = 0;
}

void fpga_link_done_isr(void) { done_flag = 1; }

void fpga_load_weights(void)
{
    digitalWrite(PIN_FPGA_LOAD_WEIGHTS, PIO_HIGH);
    digitalWrite(PIN_FPGA_LOAD, PIO_HIGH);
    for (uint32_t k = 0; k < BNN_WEIGHT_WORDS; k++)
        for (int b = 0; b < 8; b++)
            spiSendReceive((uint8_t)(bnn_weights[k] >> (8 * b)));
    digitalWrite(PIN_FPGA_LOAD, PIO_LOW);
    delay_ms(WEIGHTS_SETTLE_MS);                    // before load_weights drops
    done_flag = 0;
    digitalWrite(PIN_FPGA_LOAD_WEIGHTS, PIO_LOW);   // core runs once on a stale image: wait it out

    uint32_t t0 = millis();
    while (!done_flag && millis() - t0 <= DONE_TIMEOUT_MS) {}
}

uint8_t fpga_classify(const uint64_t bm[BITMAP_WORDS], uint16_t counts[NUM_CLASSES], int final)
{
    digitalWrite(PIN_LAT_PROBE, final ? PIO_HIGH : PIO_LOW);   // start of latency window
    done_flag = 0;
    digitalWrite(PIN_FPGA_FINAL, final ? PIO_HIGH : PIO_LOW);   // held until done: FPGA_B gets the result
    digitalWrite(PIN_FPGA_LOAD, PIO_HIGH);
    for (int i = 0; i < BITMAP_BYTES; i++) spiSendReceive(bitmap_byte(bm, i));
    digitalWrite(PIN_FPGA_LOAD, PIO_LOW);           // BNN starts

    uint32_t t0 = millis();
    while (!done_flag) if (millis() - t0 > DONE_TIMEOUT_MS) return FPGA_NO_CLASS;

    // read back with load still low (raising it would start another inference)
    uint8_t buf[FPGA_RESULT_BYTES];
    for (int i = 0; i < FPGA_RESULT_BYTES; i++) buf[i] = spiSendReceive(0);
    if (buf[0] >= NUM_CLASSES) return FPGA_NO_CLASS;   // blank image

    uint8_t best = 0;
    for (int c = 0; c < NUM_CLASSES; c++) {
        int bit = 8 + COUNT_BITS * c;                       // counts start after the class byte
        counts[c] = ((buf[bit / 8] | buf[bit / 8 + 1] << 8) >> (bit % 8)) & COUNT_MASK;
        if (counts[c] > counts[best]) best = (uint8_t)c;    // first wins a tie, like the FPGA
    }
    return best;
}
