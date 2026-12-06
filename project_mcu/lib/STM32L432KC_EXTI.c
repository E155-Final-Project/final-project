// STM32L432KC_EXTI.c
// External interrupt setup and handlers.
//
// Written for the E155 final project by Haspard Murphy.
// Register references: RM0394 Chapter 14 (EXTI) and Chapter 9.2 (SYSCFG EXTICRn).

#include "STM32L432KC.h"
#include "STM32L432KC_EXTI.h"
#include "STM32L432KC_GPIO.h"
#include "pins.h"
#include "fpga_link.h"

void extiInit(void) {
    // Enable SYSCFG so EXTICR writes land.
    RCC->APB2ENR |= RCC_APB2ENR_SYSCFGEN;

    // EXTICR[0] covers EXTI lines 0..3, 4 bits per line: 0b0000 = Port A,
    // 0b0001 = Port B, 0b0010 = Port C (same numbering as GPIO_PORT_x).
    // NVIC: EXTI0_IRQn = 6 (RM0394 Table 46).

#ifdef PIN_FPGA_DONE
    // FPGA done: PIN_FPGA_DONE (pin 0 of its port) -> EXTI0, rising edge.
    // Pull-down so it reads low (no false edges) while the FPGA isn't driving it.
    gpioEnable(gpioPinToPort(PIN_FPGA_DONE));
    pinMode(PIN_FPGA_DONE, GPIO_INPUT);
    pinResistor(PIN_FPGA_DONE, GPIO_PULL_DOWN);
    SYSCFG->EXTICR[0] = (SYSCFG->EXTICR[0] & ~(0xFu << 0))
                      | ((uint32_t)gpioPinToPort(PIN_FPGA_DONE) << 0);
    EXTI->RTSR1 |=  (1u << 0);
    EXTI->FTSR1 &= ~(1u << 0);
    EXTI->PR1    =  (1u << 0);
    EXTI->IMR1  |=  (1u << 0);
    NVIC_EnableIRQ(EXTI0_IRQn);
#endif
}

// Vector names from stm32l432xx_Vectors.s.
#ifdef PIN_FPGA_DONE
void EXTI0_IRQHandler(void) {
    if (EXTI->PR1 & (1u << 0)) {
        EXTI->PR1 = (1u << 0);                          // W1C
        fpga_link_done_isr();                             // set done_flag
    }
}
#endif
