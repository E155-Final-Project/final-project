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

volatile uint8_t exti_button_flag = 0;

uint8_t extiConsume(volatile uint8_t * flag) {
    // SysTick (and any other IRQ at same priority) could touch this; disable
    // interrupts across the read-modify-write to be safe. The critical section
    // is a handful of cycles so it does not meaningfully affect latency.
    __asm__ volatile ("cpsid i" ::: "memory");
    uint8_t v = *flag;
    *flag = 0;
    __asm__ volatile ("cpsie i" ::: "memory");
    return v;
}

void extiInit(void) {
    // GPIOB clock (PIN_FPGA_DONE = PB0, PIN_BTN_CLEAR = PB1).
    gpioEnable(GPIO_PORT_B);

    // Enable SYSCFG so EXTICR writes land.
    RCC->APB2ENR |= RCC_APB2ENR_SYSCFGEN;

    // EXTICR[0] covers EXTI lines 0..3, 4 bits per line. 0b0001 = Port B.
    // NVIC: EXTI0_IRQn = 6, EXTI1_IRQn = 7 (RM0394 Table 46).

    // Button: PB1 -> EXTI1, falling edge (press -> GND), pull-up.
    pinMode(PIN_BTN_CLEAR, GPIO_INPUT);
    pinResistor(PIN_BTN_CLEAR, GPIO_PULL_UP);
    SYSCFG->EXTICR[0] = (SYSCFG->EXTICR[0] & ~(0xFu << 4)) | (0x1u << 4);
    EXTI->RTSR1 &= ~(1u << 1);
    EXTI->FTSR1 |=  (1u << 1);
    EXTI->PR1    =  (1u << 1);                          // clear stale pending (W1C)
    EXTI->IMR1  |=  (1u << 1);
    NVIC_EnableIRQ(EXTI1_IRQn);

#ifdef PIN_FPGA_DONE
    // FPGA done: PB0 -> EXTI0, rising edge. Pull-down so it reads low (no
    // false edges) while the FPGA isn't driving it.
    pinMode(PIN_FPGA_DONE, GPIO_INPUT);
    pinResistor(PIN_FPGA_DONE, GPIO_PULL_DOWN);
    SYSCFG->EXTICR[0] = (SYSCFG->EXTICR[0] & ~(0xFu << 0)) | (0x1u << 0);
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

void EXTI1_IRQHandler(void) {
    if (EXTI->PR1 & (1u << 1)) {
        EXTI->PR1 = (1u << 1);                          // W1C
        exti_button_flag = 1;
    }
}
