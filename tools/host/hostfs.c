/* Linux file information for the test bench, kept apart because its headers clash with the kernel's. */
#include <sys/stat.h>
#include <dirent.h>
#include <stdlib.h>
#include <string.h>
struct hstat { int dir, ex; long size, mtime; };
struct hstat host_stat(const char *p) { struct stat s; struct hstat h = { 0, 0, 0, 0 }; if (!stat(p, &s)) { h.ex = 1; h.dir = S_ISDIR(s.st_mode); h.size = s.st_size; h.mtime = s.st_mtime; } return h; }
int host_list(const char *p, char names[][120], int max) { struct dirent **l; int n = scandir(p, &l, NULL, alphasort), k = 0; if (n < 0) return -1; for (int i = 0; i < n; i++) { if (strcmp(l[i]->d_name, ".") && strcmp(l[i]->d_name, "..") && k < max) strncpy(names[k++], l[i]->d_name, 119); free(l[i]); } free(l); return k; }
