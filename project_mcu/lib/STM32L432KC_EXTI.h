// STM32L432KC_EXTI.h
// External interrupt for the FPGA "done" line.
//
// Written for the E155 final project by Haspard Murphy. CMSIS style ported
// from the lab-5 EXTI driver (which used a hand-rolled register header).
//
// Handles one EXTI line: EXTI0 rising for PIN_FPGA_DONE, which calls fpga_link_done_isr().

#ifndef STM32L4_EXTI_H
#define STM32L4_EXTI_H

#include <stdint.h>

/* Configure PIN_FPGA_DONE and enable EXTI0 in NVIC. */
void extiInit(void);

#endif // STM32L4_EXTI_H
