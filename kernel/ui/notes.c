/* Notes: a list of cards and a full-screen editor that saves by itself. */
#include "shell.h"
typedef struct { char file[64], title[80], body[160]; u32 mtime; } note_t;
typedef struct { note_t *n; int cnt; scroll_t sc; bool editing; char file[64]; edit_t ed; edit_t q; u32 dirty_at; } notes_t;

static void load(notes_t *s) {
    kfree(s->n); s->n = NULL; s->cnt = 0; dirent_t *d; int n = vfs_list("/data/notes", &d); if (n > 0) s->n = kzalloc(n * sizeof(note_t));
    for (int i = 0; i < n && s->n; i++) {
        if (d[i].dir) continue;
        note_t *t = &s->n[s->cnt]; char p[140]; void *b; u32 l; snprintf(p, sizeof p, "/data/notes/%s", d[i].name); if (vfs_read(p, &b, &l)) continue;
        strlcpy(t->file, d[i].name, sizeof t->file); t->mtime = d[i].mtime; const char *c = b; while (*c == '\n' || *c == ' ') c++;
        const char *e = strchr(c, '\n'); int k = MIN(e ? (int)(e - c) : (int)strlen(c), 79); memcpy(t->title, c, k); t->title[k] = 0; if (!k) strlcpy(t->title, "Empty note", 80); if (e) { while (*e == '\n' || *e == ' ') e++; strlcpy(t->body, e, sizeof t->body); for (char *q = t->body; *q; q++) if (*q == '\n') *q = ' '; } kfree(b); s->cnt++;
    }
    kfree(d); for (int i = 1; i < s->cnt; i++) for (int k = i; k > 0 && s->n[k - 1].mtime < s->n[k].mtime; k--) { note_t t = s->n[k]; s->n[k] = s->n[k - 1]; s->n[k - 1] = t; }
}
static void save(notes_t *s) {
    if (!s->editing || !s->ed.changed) return;
    char p[140]; snprintf(p, sizeof p, "/data/notes/%s", s->file); bool empty = true; for (int i = 0; i < s->ed.len; i++) if (s->ed.s[i] > ' ') empty = false;
    int r = empty ? (vfs_stat(p, NULL) ? vfs_delete(p) : 0) : vfs_write(p, s->ed.s, s->ed.len); s->ed.changed = false; if (r) toast("Note not saved: %s", err_text(r)); else kprintf("notes: saved %s (%d bytes)\n", s->file, s->ed.len);
}
static void edit(notes_t *s, const char *file) {
    s->editing = true; edit_set(&s->ed, "");
    if (file) { strlcpy(s->file, file, sizeof s->file); char p[140]; void *b; u32 l; snprintf(p, sizeof p, "/data/notes/%s", file); if (!vfs_read(p, &b, &l)) { edit_set(&s->ed, b); kfree(b); } }
    else { datetime_t t; rtc_now(&t); snprintf(s->file, sizeof s->file, "%04d%02d%02d-%02d%02d%02d-%u.txt", t.year, t.month, t.day, t.hour, t.min, t.sec, now_ms() % 1000); }
}
static void n_open(app_t *a, const char *arg) { if (!a->st) a->st = kzalloc(sizeof(notes_t)); load(a->st); }
static void n_close(app_t *a) { notes_t *s = a->st; save(s); kfree(s->n); edit_free(&s->ed); edit_free(&s->q); kfree(s); }
static bool n_back(app_t *a) { notes_t *s = a->st; if (!s->editing) return false; save(s); s->editing = false; load(s); return true; }
static void del_cb(void *arg, int b) { app_t *a = app_top(); if (b == 1 && a && a->def == &APP_NOTES) { notes_t *s = a->st; char p[140]; snprintf(p, sizeof p, "/data/notes/%s", (char *)arg); vfs_delete(p); s->ed.changed = false; s->editing = false; load(s); toast("Note deleted"); } kfree(arg); }
static void n_frame(app_t *a, rect_t r) {
    notes_t *s = a->st; bool bk = false;
    if (s->editing) {
        int h = ui_header(r, "Note", &bk); if (bk) { n_back(a); return; }
        if (ui_icon_btn(ID(0), R(r.x + r.w - 56, r.y + 6, 48, 48), IC_DELETE, T.sub)) dialog("Delete note?", "This note will be gone for good.", "Cancel", "Delete", del_cb, kstrdup(s->file));
        rect_t q = R(r.x + 12, r.y + h, r.w - 24, r.h - h - 12); gfx_rrect(&U.g, q, 20, T.card); static u32 fresh; u32 fid = ID(1); if (!U.focus && !s->ed.len && U.now - fresh > 300 && U.enabled) { U.focus = fid; U.touch_kb = true; } fresh = U.now;
        bool was = s->ed.changed; ui_field(fid, inset(q, 8), &s->ed, "Write something", TF_MULTI | TF_PLAIN); if (s->ed.changed && !was) s->dirty_at = U.now; if (s->ed.changed && U.now - s->dirty_at > 1500) save(s);
        return;
    }
    int h = ui_header(r, "Notes", &bk); if (bk) { app_close(a); return; }
    rect_t v = R(r.x, r.y + h, r.w, r.h - h); int x = r.x + 16, w = r.w - 32;
    if (!s->cnt) { icon_at(&U.g, IC_NOTE, r.x + r.w / 2.0f - 34, v.y + 150, 68, T.line); text_box(&U.g, F_BOLD, 19, R(x, v.y + 232, w, 28), "No notes yet", TA_CENTER, T.text); text_box(&U.g, F_REG, 16, R(x, v.y + 262, w, 26), "Tap + to write the first one", TA_CENTER, T.sub); }
    clipsave_t c = ui_scroll_begin(ID(2), &s->sc, v); int y = v.y + 4 - (int)s->sc.y, y0 = y;
    for (int i = 0; i < s->cnt; i++) {
        note_t *t = &s->n[i]; rect_t q = R(x, y, w, 92); u32 id = ID(100 + i); bool hit = ui_hit(id, q); gfx_rrect(&U.g, q, 20, ui_held(id) ? T.card2 : T.card); gfx_rrect(&U.g, R(x, y + 18, 5, 56), 2.5f, 0xFFF5A524);
        text_box(&U.g, F_BOLD, 17, R(x + 20, y + 12, w - 40, 24), t->title, TA_LEFT, T.text); text_box(&U.g, F_REG, 15, R(x + 20, y + 37, w - 40, 22), t->body[0] ? t->body : "No more text", TA_LEFT, T.sub); datetime_t d; unix_to_date(t->mtime, &d); char b[40]; snprintf(b, sizeof b, "%04d-%02d-%02d %02d:%02d", d.year, d.month, d.day, d.hour, d.min); text_box(&U.g, F_REG, 12, R(x + 20, y + 63, w - 40, 18), b, TA_LEFT, T.sub);
        if (hit) { edit(s, t->file); break; } y += 104;
    }
    ui_scroll_end(&s->sc, v, c, y - y0 + 80);
    rect_t f = R(r.x + r.w - 84, r.y + r.h - 84, 62, 62); gfx_shadow(&U.g, f, 22, 10, 60); gfx_rrect(&U.g, f, 22, T.accent); icon_at(&U.g, IC_ADD, f.x + 16, f.y + 16, 30, T.on_accent); if (ui_hit(ID(3), f)) edit(s, NULL);
}
const appdef_t APP_NOTES = { .id = "notes", .name = "Notes", .tile = TILE_NOTES, .open = n_open, .frame = n_frame, .back = n_back, .close = n_close };
