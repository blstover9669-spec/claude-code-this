/* Android resources: resources.arsc tables, binary XML and asset files. */
#pragma once
#include "../core/k.h"
#include "../fs/zip.h"
typedef struct { const u8 *d; u32 n, ns, flags; const u32 *off, *soff; const u8 *str, *sty; } pool_t;
typedef struct { const u8 *spec; u32 nspec; const u8 *t[80]; int nt; } rtype_t;
typedef struct { u32 id; const u8 *chunk; pool_t types, keys; rtype_t ty[256]; char name[128]; } rpkg_t;
typedef struct { zip_t z; u8 *arsc; u32 alen; bool own_arsc; pool_t pool; rpkg_t *pkg[4]; int npkg; char path[200]; } rfile_t;
typedef struct { u16 mcc, mnc; char lang[2], country[2]; u8 orient, touch; u16 density; u8 kbd, nav, inflags; u16 w, h, sdk; u8 layout, uimode; u16 swdp, wdp, hdp; } rcfg_t;
typedef struct { rfile_t *f[8]; int n; rcfg_t cfg; } rtab_t;                              /* f[i] is asset cookie i + 1 */
typedef struct { u8 type; u32 data; int cookie; u32 resid, flags; u16 density; } rval_t;  /* cookie: index into f, -1 = none */
typedef struct { u32 name; rval_t v; } rmap_t;
typedef struct { rmap_t *m; int n, cap; u32 flags; } bag_t;
enum { RV_NULL = 0, RV_REF = 1, RV_ATTR = 2, RV_STRING = 3, RV_FLOAT = 4, RV_DIMEN = 5, RV_FRACTION = 6, RV_INT = 0x10, RV_BOOL = 0x12, RV_COLOR = 0x1C };
bool pool_init(pool_t *p, const u8 *d, u32 max);
int  pool_get(const pool_t *p, u32 i, char *out, int cap);                                /* UTF-8; -1 when missing */
const u16 *pool_get16(const pool_t *p, u32 i, u32 *len);                                  /* only for UTF-16 pools */
rfile_t *rfile_open(const u8 *zip, u32 len, const char *path);                            /* keeps a pointer into zip */
void rfile_close(rfile_t *f);
bool res_value(rtab_t *t, u32 id, int density, rval_t *out);                              /* one step, no reference following */
bool res_resolve(rtab_t *t, rval_t *v);                                                   /* follow references; keeps the last id in v->resid */
bool res_get(rtab_t *t, u32 id, rval_t *out);                                             /* value + resolve */
bool res_bag(rtab_t *t, u32 id, bag_t *b);                                                /* style/array with parents merged; caller frees b->m */
bool res_name(rtab_t *t, u32 id, char *pkg, char *type, char *entry, int cap);
u32  res_id(rtab_t *t, const char *pkg, const char *type, const char *entry);
bool res_text(rtab_t *t, const rval_t *v, char *out, int cap);
/* binary XML */
typedef struct { u8 *data; u32 len; pool_t pool; const u32 *map; u32 nmap; const u8 *start; } axml_t;
typedef struct { axml_t *x; const u8 *cur; int ev, depth; } axp_t;
enum { AX_BAD = -1, AX_START_DOC = 0, AX_END_DOC = 1, AX_START = 2, AX_END = 3, AX_TEXT = 4 };
axml_t *axml_open(u8 *data, u32 len);                                                     /* takes ownership */
void  axml_close(axml_t *x);
int   axp_next(axp_t *p);
int   axp_attrs(const axp_t *p); const u8 *axp_attr(const axp_t *p, int i);               /* 20-byte ResXMLTree_attribute */
u32   axp_attr_res(const axp_t *p, int i);
int   axp_find(const axp_t *p, u32 resid);                                                /* attribute index or -1 */
