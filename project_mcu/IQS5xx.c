#ifndef __IQS5XX_C
#define __IQS5XX_C


#include <stdint.h>
#include "IQS5xx.h"
#include "STM32L432KC_I2C.h"
#include "STM32L432KC_GPIO.h"
#include "STM32L432KC_SYSTICK.h"
#include "pins.h"

// 1 = print init steps, register values and RDY timing over UART.
#define IQS_DEBUG 1

#if IQS_DEBUG
#include "STM32L432KC_USART.h"
// Messages are buffered and printed once the comms window closes (or a step
// fails): a ~2 ms UART print inside the window can make the chip time out.
static struct { const char * s; uint32_t v; } dbg_log[24];
static uint8_t dbg_n;
static void dbg(const char * s, uint32_t v){
  if (dbg_n < 24) { dbg_log[dbg_n].s = s; dbg_log[dbg_n].v = v; dbg_n++; }
}
static void dbg_flush(void){
  for (uint8_t i = 0; i < dbg_n; i++) {
    uart_puts("[iqs] "); uart_puts(dbg_log[i].s); uart_print_u32(dbg_log[i].v);
    uart_puts(" (0x"); uart_print_hex8((uint8_t)(dbg_log[i].v >> 8));
    uart_print_hex8((uint8_t)dbg_log[i].v); uart_puts(")\r\n");
  }
  dbg_n = 0;
}
#else
#define dbg(s, v)    ((void)0)
#define dbg_flush()  ((void)0)
#endif

// Run one init step: log its result, print the log and bail out on error.
#define STEP(name, call) do { err = (call); dbg(name " -> err ", (uint32_t)err); \
                              if (err) { dbg_flush(); return err; } } while (0)


// Read n bytes starting at 16-bit register `address` into data.
int read_IQS5xx(uint16_t address, uint8_t * data, uint16_t n){
  uint8_t addr_bytes[2] = { (uint8_t)(address >> 8), (uint8_t)address };
  return i2cWriteRead(IQS5xx_ADDR, addr_bytes, 2, data, n);
}

// Write a 16-bit value to 16-bit register `address`.
int write_IQS5xx(uint16_t address, uint16_t data){
  uint8_t bytes[4] = {
    (uint8_t)(address >> 8), (uint8_t)address,
    (uint8_t)(data >> 8),    (uint8_t)data
  };
  return i2cWrite(IQS5xx_ADDR, bytes, 4);
}

// Wait up to timeout_ms for RDY to go high (comms window open).
int wait_rdy_IQS5xx(uint32_t timeout_ms){
  uint32_t start = millis();
  while (!digitalRead(PIN_I2C_RDY))
    if (millis() - start >= timeout_ms) {
      dbg("RDY timeout, waited ms ", timeout_ms);
      dbg("  NRST pin level ", (uint32_t)digitalRead(PIN_I2C_NRST));
      dbg_flush();   // no window open, safe to print now
      return I2C_ERR_TIMEOUT;
    }
  return I2C_OK;
}

// Close the comms window: write 1 byte to END_WINDOW (0xEEEE), then wait for
// RDY to drop. RDY lags the STOP, so without this wait a fast caller sees the
// old window's RDY still high, starts a transfer outside a window, and the chip
// clock-stretches SCL for a whole scan (longer than the I2C timeout).
int end_window_IQS5xx(void){
  uint8_t end[3] = { END_WINDOW >> 8, END_WINDOW & 0xFF, 0x00 };
  int err = i2cWrite(IQS5xx_ADDR, end, 3);
  if (err) return err;
  uint32_t start = millis();
  while (digitalRead(PIN_I2C_RDY))
    if (millis() - start >= 10) return I2C_ERR_TIMEOUT;
  return I2C_OK;
}

// Channel order in the Delta array (0 = tx*TotalRx+rx, 1 = tx*10+rx, 2 = rx*TotalTx+tx).
#define IQS5xx_DELTA_MAP 1

// Pad size, read from TotalRx/TotalTx in init_IQS5xx().
static uint8_t pad_rx = IQS5xx_MAX_RX, pad_tx = IQS5xx_MAX_TX;

void size_IQS5xx(uint8_t * n_rx, uint8_t * n_tx){
  *n_rx = pad_rx;
  *n_tx = pad_tx;
}

// Read all 300 delta bytes (two reads: the I2C driver max is 255 per transfer)
// and unpack the signed, high-byte-first values into delta[tx][rx].
int read_delta_IQS5xx(int16_t delta[IQS5xx_MAX_TX][IQS5xx_MAX_RX]){
  uint8_t raw[2 * IQS5xx_MAX_RX * IQS5xx_MAX_TX];
  int err;
  if ((err = read_IQS5xx(Delta_adr, raw, 150))) return err;
  if ((err = read_IQS5xx(Delta_adr + 150, &raw[150], 150))) return err;
  for (uint8_t tx = 0; tx < pad_tx; tx++)
    for (uint8_t rx = 0; rx < pad_rx; rx++) {
      uint8_t i = IQS5xx_DELTA_MAP == 0 ? tx * pad_rx + rx
                : IQS5xx_DELTA_MAP == 1 ? tx * IQS5xx_MAX_RX + rx
                :                         rx * pad_tx + tx;
      delta[tx][rx] = (int16_t)((raw[2*i] << 8) | raw[2*i + 1]);
    }
  return I2C_OK;
}

// One 9-byte read from NoOfFingers (0x0011): fingers, RelativeX/Y (2+2, unused),
// then finger 1 AbsoluteX (0x0016) and AbsoluteY (0x0018), high byte first.
int read_xy_IQS5xx(uint8_t * fingers, uint16_t * x, uint16_t * y){
  uint8_t b[9];
  int err = read_IQS5xx(NoOfFingers_adr, b, sizeof b);
  if (err) return err;
  *fingers = b[0];
  *x = (uint16_t)((b[AbsoluteX_adr - NoOfFingers_adr] << 8) | b[AbsoluteX_adr - NoOfFingers_adr + 1]);
  *y = (uint16_t)((b[AbsoluteY_adr - NoOfFingers_adr] << 8) | b[AbsoluteY_adr - NoOfFingers_adr + 1]);
  return I2C_OK;
}

// Hardware reset: hold NRST (active low) low for 1 ms, then release it.
void reset_IQS5xx(void){
  digitalWrite(PIN_I2C_NRST, PIO_LOW);
  delay_ms(1);
  digitalWrite(PIN_I2C_NRST, PIO_HIGH);   // open-drain: releases, pull-up takes it high
}

// Configure the IQS5xx for fast streaming Returns an I2C_* code.
int init_IQS5xx(void){
  i2cInit(PIN_I2C_SCL, PIN_I2C_SDA);
  gpioEnable(gpioPinToPort(PIN_I2C_RDY));
  pinMode(PIN_I2C_RDY, GPIO_INPUT);
  // Pull-down: RDY reads low while the chip isn't driving it (in reset or
  // booting), so wait_rdy_IQS5xx() can't pass early on a floating pin.
  pinResistor(PIN_I2C_RDY, GPIO_PULL_DOWN);

  // NRST: open-drain output with pull-up. Set the output high before switching
  // to output mode so the pin never glitches low (which would reset the chip).
  gpioEnable(gpioPinToPort(PIN_I2C_NRST));
  digitalWrite(PIN_I2C_NRST, PIO_HIGH);
  pinOutputType(PIN_I2C_NRST, GPIO_OPEN_DRAIN);
  pinResistor(PIN_I2C_NRST, GPIO_PULL_UP);
  pinMode(PIN_I2C_NRST, GPIO_OUTPUT);
  reset_IQS5xx();   // known state, even if only the MCU was reset

  uint8_t cfg[2];
  int err;
  dbg("after reset, RDY level ", (uint32_t)digitalRead(PIN_I2C_RDY));
  uint32_t t0 = millis();
  STEP("wait RDY", wait_rdy_IQS5xx(500));
  dbg("RDY high after ms ", millis() - t0);

  // Pad size (TotalRx, TotalTx); keep the 10 x 15 maximum if it looks wrong.
  uint8_t dims[2];
  STEP("read TotalRx/Tx", read_IQS5xx(TotalRx_adr, dims, 2));
  if (dims[0] && dims[0] <= IQS5xx_MAX_RX && dims[1] && dims[1] <= IQS5xx_MAX_TX) {
    pad_rx = dims[0];
    pad_tx = dims[1];
  }
  dbg("TotalRx ", pad_rx);
  dbg("TotalTx ", pad_tx);

#if IQS_DEBUG
  uint8_t pn[2];
  STEP("read ProductNumber", read_IQS5xx(ProductNumber_adr, pn, 2));
  dbg("ProductNumber (IQS550 = 40) ", ((uint32_t)pn[0] << 8) | pn[1]);
#endif

  // SystemControl0 = ACK_RESET, MODE_SELECT = Active; SystemControl1 = 0.
  STEP("write SystemControl0", write_IQS5xx(SystemControl0_adr, ACK_RESET << 8));
  // Scan every 1 ms (runs flat out if a scan takes longer).
  STEP("write ActiveRR", write_IQS5xx(ActiveRR_adr, 1));
  // SFGestureEnable = MFGestureEnable = 0 (gestures off).
  STEP("write GestureEnable", write_IQS5xx(SFGestureEnable_adr, 0));
  // Plain 16-byte i2cRead per frame starts at GestureEvents0.
  STEP("write DefaultReadAdr", write_IQS5xx(DefaultReadAdr_adr, GestureEvents0_adr));

  // SystemConfig0: manual mode control (stay in Active), setup complete.
  // SystemConfig1: event mode off, so a window opens after every scan.
  STEP("read SystemConfig0/1", read_IQS5xx(SystemConfig0_adr, cfg, 2));
  dbg("  SystemConfig0/1 before ", ((uint32_t)cfg[0] << 8) | cfg[1]);
  cfg[0] |= MANUAL_CONTROL | SETUP_COMPLETE;
  cfg[1] &= ~EVENT_MODE;
  STEP("write SystemConfig0/1", write_IQS5xx(SystemConfig0_adr, (cfg[0] << 8) | cfg[1]));
  dbg("  SystemConfig0/1 after ", ((uint32_t)cfg[0] << 8) | cfg[1]);

  STEP("end window", end_window_IQS5xx());
  dbg("after end window, RDY level ", (uint32_t)digitalRead(PIN_I2C_RDY));
  dbg_flush();
  return I2C_OK;
}

#endif
