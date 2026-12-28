#pragma once
#include <stddef.h>
void *kmalloc(size_t); void *krealloc(void *, size_t); void kfree(void *);
#define malloc kmalloc
#define realloc krealloc
#define free kfree
