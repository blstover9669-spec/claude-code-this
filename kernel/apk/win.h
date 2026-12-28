/* Windows of a running APK: each has its own bitmap, all are combined into the app's surface. */
#pragma once
#include "vm.h"
typedef struct win { struct win *next; int id, type, x, y, w, h; bool alive, visible, media, opaque, fresh, drawn; int locked; float alpha, dim; bitmap_t *bm; void *bmh; struct win *parent; u32 posted; } win_t;
void win_posted(jthread *t, win_t *w);                           /* new content: combine and show */
