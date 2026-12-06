// classes.h
// The 47 EMNIST balanced classes the BNN can output.

#ifndef CLASSES_H
#define CLASSES_H

#include <stdint.h>

#define NUM_CLASSES 47

// Character for a class index, or '?' if it isn't one
char class_char(uint8_t idx);

#endif