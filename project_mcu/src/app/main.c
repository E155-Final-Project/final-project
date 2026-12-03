// main.c -- E155 final project MCU firmware: board init, on-target tests, app loop.

#include <stdint.h>

#include "STM32L432KC.h"
#include "pins.h"

#include "fpga_link.h"
#include "mcu_tests.h"
#include "ui.h"

static void boardInit(void) {
    configureClock();                               // 80 MHz, 4 WS flash, PLL
    systickInit();                                  // 1 kHz tick

    initUSART(USART2_ID, UART_BAUD);                // ST-Link VCP
    uart_puts("\r\n\r\n=== E155 final project MCU ===\r\n");
    uart_puts("SYSCLK=80MHz PCLK1=80MHz USART2 250000 8N1\r\n");

    gpioEnable  (GPIO_PORT_B);                      // clear button (PB1) + LED (LD3)
    pinMode     (PIN_BTN_CLEAR, GPIO_INPUT);
    pinResistor (PIN_BTN_CLEAR, GPIO_PULL_UP);
    pinMode     (PIN_LED, GPIO_OUTPUT);
    digitalWrite(PIN_LED, PIO_LOW);

    initSPI(/*br=*/3, /*cpol=*/0, /*cpha=*/0);      // SPI1 Mode 0, 5 MHz
    fpga_link_init();

    i2cInit(PIN_I2C_SCL, PIN_I2C_SDA);              // I2C1 400 kHz
    extiInit();                                     // button (and FPGA done, if enabled)

    test_fpga_link();                               // FPGA smoke test (skipped without PIN_FPGA_DONE)
}

int main(void) {
    boardInit();

    for (;;) {                                      // trackpad bring-up, retried every 100 ms; remove to run the app
        test_i2c_scan();                            // does the IQS5xx answer at all, RDY or not?
        test_touchpad_stream();
        delay_ms(100);
    }

    test_raster_print();
    ui_init();

    uint32_t last_beat = 0;
    for (;;) {
        uint32_t now = millis();

        int pressed = !digitalRead(PIN_BTN_CLEAR);  // button, active low
        switch (ui_button_update(pressed, now)) {
        case UI_EVENT_SHORT: uart_puts("clear\r\n"); ui_led_pulse(now); break;
        case UI_EVENT_LONG:  uart_puts("long press: FPGA reset\r\n"); break;
        default: break;
        }
        digitalWrite(PIN_LED, ui_led_level(now));

        if ((uint32_t)(now - last_beat) >= 1000) {  // 1 Hz heartbeat
            last_beat = now;
            uart_puts("alive\r\n");
        }

        delay_ms(1);
    }
}
