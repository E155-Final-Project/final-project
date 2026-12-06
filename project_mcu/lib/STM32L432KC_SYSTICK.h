// STM32L432KC_SYSTICK.h
// Millisecond time base. Call systickInit() after configureClock().

#ifndef STM32L4_SYSTICK_H
#define STM32L4_SYSTICK_H

#include <stdint.h>

/* Program SysTick for a 1 kHz interrupt from SYSCLK/8. */
void systickInit(void);

/* Monotonic milliseconds since systickInit(). Overflows after ~49.7 days. */
uint32_t millis(void);

/* Busy-wait. Uses millis() so it is resistant to preemption. */
void delay_ms(uint32_t ms);

/* CPU cycles from the DWT counter, for timing things shorter than a ms.
 * Wraps every ~53 s, so only subtract readings taken close together. */
#define CYCLES_PER_US 80u
uint32_t cycles(void);

#endif // STM32L4_SYSTICK_H
