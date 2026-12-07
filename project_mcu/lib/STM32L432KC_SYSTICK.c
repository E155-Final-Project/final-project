// STM32L432KC_SYSTICK.c
// 1 ms SysTick tick from the 10 MHz AHB/8 clock. Written by Haspard Murphy.

#include <stm32l432xx.h>
#include "STM32L432KC_SYSTICK.h"

static volatile uint32_t s_millis = 0;

void systickInit(void) {
    // SYSCLK/8 = 80 MHz / 8 = 10 MHz.  Reload for 1 ms = 10 000 ticks.
    SysTick->CTRL = 0;                                  // disable while editing
    SysTick->LOAD = 10000u - 1u;                        // VERIFY: assumes 80 MHz
    SysTick->VAL  = 0;
    SysTick->CTRL = SysTick_CTRL_ENABLE_Msk | SysTick_CTRL_TICKINT_Msk;
    // CLKSOURCE bit left 0 -> processor clock / 8

    // Start the DWT cycle counter too, for cycles().
    CoreDebug->DEMCR |= CoreDebug_DEMCR_TRCENA_Msk;
    DWT->CTRL |= DWT_CTRL_CYCCNTENA_Msk;
}

uint32_t millis(void) {
    return s_millis;
}

void delay_ms(uint32_t ms) {
    uint32_t start = s_millis;
    while ((uint32_t)(s_millis - start) < ms) {
        __asm__ volatile ("wfi");                       // sleep until next tick
    }
}

uint32_t cycles(void) {
    return DWT->CYCCNT;
}

// Vector matches stm32l432xx_Vectors.s (SysTick_Handler).
void SysTick_Handler(void) {
    s_millis++;
}
