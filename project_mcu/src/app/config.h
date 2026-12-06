// config.h
// Tuning knobs for stroke capture and the rasterizer.

#ifndef CONFIG_H_INCLUDED
#define CONFIG_H_INCLUDED

/* Stroke capture */
#define STROKE_MAX_POINTS       1024
#define STROKE_END_GAP_MS       500     // finger up this long = character done
#define STROKE_LIFT_DEBOUNCE_MS 30      // shorter lifts are dropouts, not new strokes

/* Rasterizer */
#define RAST_SUB        8       // sub-pixel steps per pixel
#define RAST_TARGET_PX  22      // longest side of the drawn character, in pixels
#define RAST_INK        12      // brush radius, in sub-pixels
#define RAST_THRESHOLD  128     // gray at or above this is ink, same as training

/* Touchpad orientation: the pad is mounted 180 degrees turned.
 * Host tests replay old Trill strokes, so they override these with 0/0/0. */
#ifndef RAST_SWAP_XY
#define RAST_SWAP_XY    0
#endif
#ifndef RAST_FLIP_X
#define RAST_FLIP_X     1
#endif
#ifndef RAST_FLIP_Y
#define RAST_FLIP_Y     1
#endif

_Static_assert(RAST_TARGET_PX * RAST_SUB > 2 * RAST_INK, "brush is wider than the character");

#endif
