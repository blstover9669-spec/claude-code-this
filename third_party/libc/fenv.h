#pragma once
#define FE_TONEAREST 0
#define FE_DOWNWARD 1
#define FE_UPWARD 2
#define FE_TOWARDZERO 3
static inline int fesetround(int m) { unsigned c; __asm__ volatile("stmxcsr %0" : "=m"(c)); c = (c & ~0x6000u) | ((unsigned)m << 13); __asm__ volatile("ldmxcsr %0" :: "m"(c)); return 0; }
static inline int fegetround(void) { unsigned c; __asm__ volatile("stmxcsr %0" : "=m"(c)); return c >> 13 & 3; }
