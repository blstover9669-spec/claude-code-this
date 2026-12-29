#pragma once
#include <stddef.h>
void *kmalloc(size_t); void *krealloc(void *, size_t); void kfree(void *);
#define malloc kmalloc
#define realloc krealloc
#define free kfree
static inline int abs(int v) { return v < 0 ? -v : v; }
void qsort(void *, size_t, size_t, int (*)(const void *, const void *));
