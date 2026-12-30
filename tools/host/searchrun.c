/* Tries the search engine without a network: searchrun ROOT [-l URL file.html]... "question"... */
#include "../../kernel/web/search.h"
#include "../../kernel/fs/fs.h"
#undef printf
extern int printf(const char *, ...); typedef struct _IO_FILE FILE; extern FILE *fopen(const char *, const char *); extern int fclose(FILE *); extern size_t fwrite(const void *, size_t, size_t, FILE *);
extern void host_init(void); extern u8 *host_file(const char *p, u32 *n); static const char *root; int vfs_read(const char *p, void **b, u32 *n) { char f[600]; snprintf(f, sizeof f, "%s%s", root, p); *b = host_file(f, n); return *b ? 0 : E_NOENT; } int vfs_write(const char *p, const void *b, u32 n) { return 0; } int vfs_delete(const char *p) { return 0; } int net_status(void) { return 0; } void ev_kick(void) {}
int main(int c, char **v) {
    host_init(); root = v[1]; se_load(); for (int i = 2; i < c; i++) {
        if (!strcmp(v[i], "-l")) { u32 n; u8 *d = host_file(v[i + 2], &n); arena_t a = {0}; if (d) printf("learn %s: %d\n", v[i + 1], se_learn(v[i + 1], html_parse(&a, (char *)d, (int)n, true))); i += 2; continue; }
        if (!strcmp(v[i], "-r")) { u32 n; char *t = (char *)host_file(v[++i], &n); for (; i + 1 < c && v[i + 1][0] == '/'; i++) printf("%-40s %s\n", v[i + 1], se_allowed(t, v[i + 1]) ? "may read" : "keep out"); continue; }
        if (!strcmp(v[i], "-p")) { str_t o = {0}; se_page(v[++i], &o); FILE *f = fopen(v[++i], "wb"); fwrite(o.s, 1, o.len, f); fclose(f); continue; }
        char l[300]; printf("? %s\n", v[i]); for (int k = 0; k < 4; k++) if (se_top(v[i], k, l, sizeof l) > k) printf("   %s\n", l); }
    return 0;
}
