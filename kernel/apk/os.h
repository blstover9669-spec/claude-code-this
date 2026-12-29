/* Handles behind java.io.FileDescriptor numbers. */
#pragma once
#include "vm.h"
#define MAXFD 200
enum { H_FREE, H_FILE, H_DIR, H_NULL, H_RANDOM, H_PIPE, H_SOCK };
typedef struct hnd { u8 kind; bool wr, app, dirty; int refs; u8 *d; u32 n, cap, pos; char path[300]; struct hnd *peer; void *priv; int (*read)(jthread *t, struct hnd *h, u8 *b, u32 n); int (*write)(jthread *t, struct hnd *h, const u8 *b, u32 n); void (*close)(struct hnd *h); } hnd_t;
typedef struct { hnd_t *h[MAXFD]; } os_t;
void   os_err(jthread *t, const char *fn, int e);
int    os_path(jvm *vm, const char *in, char *o, int cap);       /* app path to real path; 0 no access, 1 read, 3 read and write */
int    os_new(jthread *t, int kind); hnd_t *os_h(jthread *t, jobj *fd); jobj *os_fdobj(jthread *t, int i);
int    os_open(jthread *t, const char *path, int flags); int os_open_mem(jthread *t, const char *name, u8 *d, u32 n);   /* takes d */
int    os_read(jthread *t, hnd_t *h, u8 *b, u32 n, i64 at); int os_write(jthread *t, hnd_t *h, const u8 *b, u32 n, i64 at);
void   os_end(jvm *vm); void db_end(jvm *vm); void dev_end(jvm *vm); void media_end(jvm *vm);
