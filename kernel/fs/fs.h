/* Files: the OSDrive (partitions + SFS), CD discs, and one path namespace over them. */
#pragma once
#include "../drv/drv.h"

enum { E_NOENT = -2, E_IO = -5, E_NOMEM = -12, E_EXIST = -17, E_INVAL = -22, E_NOSPC = -28, E_RO = -30 };
const char *err_text(int e);

/* ---- SFS: small copy-on-write filesystem ---- */
typedef struct { u32 start, count; } ext_t;
typedef struct { char *path; u8 dir; u32 size, mtime; u8 sha[32]; int next; ext_t *ext; } node_t;
typedef struct sfs {
    blkdev_t *dev; u64 lba; u32 blocks; u64 seq; u32 meta_start, meta_count;
    node_t *n; int nn, cap; u32 *map; u32 used, high;                    /* high: end of the area ever written */
    ext_t *freed; int nfreed, capfreed;
    int batch; bool dirty, ro; mutex_t lock;
} sfs_t;
#define SFS_BLK 4096u
int    sfs_format(blkdev_t *d, u64 lba, u32 blocks);
sfs_t *sfs_mount(blkdev_t *d, u64 lba, u32 blocks);
void   sfs_unmount(sfs_t *s);
int    sfs_read(sfs_t *s, const char *path, void **buf, u32 *len);      /* adds a trailing NUL */
int    sfs_write(sfs_t *s, const char *path, const void *buf, u32 len); /* atomic replace, makes parents */
int    sfs_mkdir(sfs_t *s, const char *path);
int    sfs_delete(sfs_t *s, const char *path);                          /* recursive */
int    sfs_rename(sfs_t *s, const char *from, const char *to);
node_t *sfs_find(sfs_t *s, const char *path);
void   sfs_begin(sfs_t *s);
int    sfs_commit(sfs_t *s);
int    sfs_verify_file(sfs_t *s, node_t *n);                            /* 0 = content matches its hash */

/* ---- OSDrive ---- */
typedef struct {
    char magic[8];                       /* "SANSASOS" */
    u32  layout, build; char version[16];
    u32  boot_lba, boot_secs, sys_lba, sys_blocks, data_lba, data_blocks;
    u8   sys_digest[32];                 /* trusted digest of every system file */
    u32  flags, installs, kernel_len, sysimg_len; u8 boot_sha[32];
    u8   sha[32];                        /* of everything above */
} PACKED oshdr_t;
enum { OSF_BRICKED = 1, OSF_LOCKED = 2, OSF_FRESH = 4 };
typedef struct { blkdev_t *dev; oshdr_t h; sfs_t *sys, *data; } osdrive_t;
extern osdrive_t g_os;
typedef void (*log_fn)(const char *line);
bool osd_find(void);                                                    /* locate and read the header */
bool osd_blank(blkdev_t *d);                                            /* completely empty disk? */
blkdev_t *osd_pick_target(bool *foreign);                               /* disk to install to */
int  osd_install(blkdev_t *d, log_fn log);                /* Device reset */
int  osd_update(volatile u64 *plan);                                    /* rewrite the system, keep data; plan = bytes of drive work */
int  osd_wipe_data(volatile u64 *plan);                                 /* Factory reset: overwrite, read back, new filesystem */
int  osd_mount(void);
bool osd_verify(char *why, int cap);                      /* verified boot */
void osd_digest(sfs_t *s, u8 out[32]);
int  osd_put_header(void);

/* ---- system image archive (from the ISO) ---- */
typedef struct { const char *path; const u8 *data; u32 len; const u8 *sha; } simg_t;
int  simg_count(void);
bool simg_get(int i, simg_t *out);
const u8 *simg_find(const char *path, u32 *len);
u32  simg_build(void); const char *simg_version(void);

/* ---- one namespace: /system /data /cdrom0 .. ---- */
typedef struct { char name[120]; bool dir; u32 size, mtime; } dirent_t;
int  vfs_read(const char *path, void **buf, u32 *len);
int  vfs_write(const char *path, const void *buf, u32 len);
int  vfs_mkdir(const char *path);
int  vfs_delete(const char *path);
int  vfs_rename(const char *from, const char *to);
int  vfs_copy(const char *from, const char *to);
bool vfs_stat(const char *path, dirent_t *out);
int  vfs_list(const char *dir, dirent_t **out);                         /* count, sorted; caller frees */
void vfs_free_space(u32 *free_kb, u32 *total_kb);
int  iso_refresh(void);                                                 /* rescan CD drives; returns discs with files */
const char *path_base(const char *p);
