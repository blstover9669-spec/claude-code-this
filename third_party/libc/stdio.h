#pragma once
#include <stddef.h>
#include <stdarg.h>
int snprintf(char *, size_t, const char *, ...); int vsnprintf(char *, size_t, const char *, va_list); void kprintf(const char *, ...);
typedef struct FILE FILE;                                                /* only debugging output uses these: it goes to the kernel's log */
#define stdout ((FILE *)0)
#define stderr ((FILE *)0)
#define printf(...) (kprintf(__VA_ARGS__), 0)
#define fprintf(f, ...) (kprintf(__VA_ARGS__), 0)
#define putchar(c) (kprintf("%c", (int)(c)), 0)
#define fputc(c, f) (kprintf("%c", (int)(c)), 0)
#define fputs(s, f) (kprintf("%s", s), 0)
#define fwrite(p, s, n, f) ((void)(p), (size_t)(n))
#define fflush(f) ((void)0)
