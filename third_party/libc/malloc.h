#pragma once
#include <stdlib.h>
static inline size_t malloc_usable_size(void *p) { (void)p; return 0; }
