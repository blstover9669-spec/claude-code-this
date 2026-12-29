#pragma once
#include <stddef.h>
void *kmalloc(size_t); void *krealloc(void *, size_t); void kfree(void *);
#define malloc kmalloc
#define realloc krealloc
#define free kfree
static inline int abs(int v) { return v < 0 ? -v : v; }
void qsort(void *, size_t, size_t, int (*)(const void *, const void *));
void *kzalloc(size_t); static inline void *calloc(size_t n, size_t m) { return kzalloc(n * m); }
void abort(void) __attribute__((noreturn)); double strtod(const char *, char **); int atoi(const char *);
static inline void exit(int c) { (void)c; abort(); }
#define alloca __builtin_alloca
