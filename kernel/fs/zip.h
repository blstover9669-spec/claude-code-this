/* ZIP archives (APK and packaged .sapp files). */
#pragma once
#include "fs.h"
typedef struct { char *name; u32 off, csize, usize, crc; u16 method; } zent_t;
typedef struct { const u8 *d; u32 len; int n; zent_t *e; } zip_t;
bool zip_open(zip_t *z, const u8 *d, u32 len);                          /* data must stay alive */
int  zip_find(const zip_t *z, const char *name);
int  zip_read(const zip_t *z, int i, u8 **out, u32 *len);               /* checks the CRC; NUL-terminated copy */
int  zip_get(const zip_t *z, const char *name, u8 **out, u32 *len);
void zip_close(zip_t *z);
