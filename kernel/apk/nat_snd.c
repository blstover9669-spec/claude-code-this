/* android.media on top of our mixer and decoders: AudioTrack, SoundPool, MediaPlayer, ToneGenerator. */
#include "nat.h"
#include "os.h"
#include "../snd/snd.h"
#include "../drv/drv.h"
#include "../net/net.h"
extern void *apk_wait_obj(jvm *vm);
enum { K_TRACK, K_POOL, K_PLAYER, K_TONE };
typedef struct node { struct node *next; jvm *vm; int kind; jobj *weak; } node_t; static node_t *nodes; static mutex_t nl; static int g_sess = 1;
static void reg(jthread *t, node_t *n, int kind, jobj *weak) { n->vm = t->vm; n->kind = kind; n->weak = weak; if (weak) pin(t->vm, weak); mutex_lock(&nl); n->next = nodes; nodes = n; mutex_unlock(&nl); }
static void unreg(node_t *n) { mutex_lock(&nl); for (node_t **p = &nodes; *p; p = &(*p)->next) if (*p == n) { *p = n->next; break; } mutex_unlock(&nl); if (n->weak) unpin(n->vm, n->weak); n->weak = NULL; }
static void *hp(jobj *o, const char *f) { jfield *k = field_find(o->cls, f, "J"); return k ? (void *)o->f[k->slot] : NULL; } static void sp(jobj *o, const char *f, void *p) { jfield *k = field_find(o->cls, f, "J"); if (k) { o->f[k->slot] = (u32)p; o->f[k->slot + 1] = 0; } }
static void post(jthread *t, const char *cls, jobj *weak, int what, int a1, int a2) { if (weak) jcalls(t, cls, "postEventFromNative", "(Ljava/lang/Object;IIILjava/lang/Object;)V", NULL, (u32)weak, what, a1, a2, 0); }
static void nap(jthread *t, const void *o, u32 ms) { u32 f = irq_save(); gil_unlock(t); wait_on(o, ms); irq_restore(f); gil_lock(t); }
static u8 *slurp(jthread *t, jobj *fd, i64 off, i64 len, u32 *n) {                         /* a part of an open file */
    hnd_t *h = os_h(t, fd); if (!h) return NULL; u32 cap = len < 0 || len > 64 << 20 ? 65536 : (u32)len, k = 0; u8 *b = kmalloc(cap + 1); while (b) { if (k == cap) { if (len >= 0 && k >= len) break; if (cap >= 64u << 20) break; cap *= 2; u8 *q = krealloc(b, cap + 1); if (!q) break; b = q; } int r = os_read(t, h, b + k, cap - k, off + k); if (r <= 0 || t->exc) break; k += (u32)r; } *n = k; if (t->exc) { kfree(b); b = NULL; } return b;
}

/* ---- AudioTrack ---- */
typedef struct { node_t n; voice_t *v; int ch, enc, fb; bool stat, on; u32 cap, base, fill; i16 *mem; int sess; i32 mark, per; u32 next; bool marked; } at_t;
#define AT at_t *k = hp(REF(a[0]), "mNativeTrackInJavaObj"); if (!k) return
static u32 at_pos(at_t *k) { return (u32)(k->v->pos >> 32) - k->base; }
N(at_setup) {
    int ch = 0, enc = (int)a[6]; for (u32 m = a[4] ? a[4] : a[5]; m; m &= m - 1) ch++; if (ch < 1 || ch > 8 || (enc != 2 && enc != 3 && enc != 4)) { r[0] = (u32)-19; return; }
    at_t *k = kzalloc(sizeof *k); k->ch = ch; k->enc = enc; k->fb = ch * (enc == 3 ? 1 : enc == 4 ? 4 : 2); k->stat = a[8] == 0; k->cap = MAX(a[7] / k->fb, 256u); int c = MIN(ch, 2); if (k->stat) { k->mem = kzalloc(k->cap * c * 2 + 16); k->v = k->mem ? snd_clip(k->mem, 0, c, a[3]) : NULL; } else k->v = snd_stream(c, a[3], MAX(k->cap, a[3] / 16)); if (!k->v) { kfree(k->mem); kfree(k); r[0] = (u32)-20; return; }
    jarr *s = ARR(a[9]); if (s && s->len) { if (!s->i[0]) s->i[0] = ++g_sess; k->sess = s->i[0]; } reg(t, &k->n, K_TRACK, REF(a[1])); sp(REF(a[0]), "mNativeTrackInJavaObj", k); r[0] = 0;
}
static void at_free(at_t *k) { snd_free(k->v); kfree(k->mem); unreg(&k->n); kfree(k); }
N(at_release) { AT; sp(REF(a[0]), "mNativeTrackInJavaObj", NULL); at_free(k); }
N(at_start) { AT; if (k->stat && k->v->done) snd_reset(k->v, k->v->loops ? k->v->l0 : 0); k->v->ending = false; k->on = true; if (!k->stat || k->v->l1) snd_start(k->v); }
N(at_stop) { AT; k->on = false; if (k->stat) { snd_pause(k->v); snd_reset(k->v, 0); } else k->v->ending = true; k->marked = false; } N(at_pause) { AT; k->on = false; snd_pause(k->v); } N(at_flush) { AT; if (k->stat || k->on) return; snd_drop(k->v); k->base = (u32)(k->v->pos >> 32); }
static void cvt(at_t *k, const u8 *s, i16 *o, u32 n) { int c = MIN(k->ch, 2); for (u32 i = 0; i < n; i++, s += k->fb) for (int j = 0; j < c; j++) *o++ = k->enc == 2 ? ((const i16 *)s)[j] : k->enc == 3 ? (i16)((s[j] - 128) << 8) : (i16)(CLAMP(((const float *)s)[j], -1, 1) * 32767); }
static int at_write(jthread *t, at_t *k, jobj *arr, u32 off, u32 bytes, bool block) {      /* returns bytes */
    u32 n = bytes / k->fb, done = 0; i16 b[512 * 2]; const u8 *s = ARR(arr)->b + off;
    if (k->stat) { if (k->fill >= k->cap) k->fill = 0; n = MIN(n, k->cap - k->fill); cvt(k, s, k->mem + k->fill * MIN(k->ch, 2), n); k->fill += n; k->v->frames = k->fill; if (!k->v->loops) k->v->l1 = k->fill; if (k->on && !k->v->on) snd_start(k->v); return (int)(n * k->fb); }
    if (k->v->ending && k->on) k->v->ending = false; while (done < n) { u32 m = MIN(MIN(n - done, 512u), snd_room(k->v)); if (m) { cvt(k, s + done * k->fb, b, m); snd_write(k->v, b, m); done += m; if (k->on && !k->v->on) snd_start(k->v); continue; } if (!block || !k->v->on || *t->vm->stop) break; nap(t, k->v, 40); } return (int)(done * k->fb);
}
N(at_wb) { AT; NPE(a[1]); r[0] = (u32)at_write(t, k, REF(a[1]), a[2], a[3], a[5]); } N(at_ws) { AT; NPE(a[1]); r[0] = (u32)at_write(t, k, REF(a[1]), a[2] * 2, a[3] * 2, a[5]) / 2; } N(at_wf) { AT; NPE(a[1]); r[0] = (u32)at_write(t, k, REF(a[1]), a[2] * 4, a[3] * 4, a[5]) / 4; }
N(at_reload) { AT; snd_reset(k->v, 0); r[0] = 0; } N(at_frames) { AT; r[0] = k->cap; } N(at_vol) { AT; k->v->vl = FL(a[1]); k->v->vr = FL(a[2]); } N(at_srate) { AT; if ((i32)a[1] < 1000) { r[0] = (u32)-2; return; } k->v->rate = a[1]; r[0] = 0; } N(at_grate) { AT; r[0] = k->v->rate; }
N(at_params) { AT; NPE(a[1]); u32 set = get_i(REF(a[1]), "mSet", NULL); if (set & 4) k->v->speed = CLAMP(FL(get_i(REF(a[1]), "mSpeed", NULL)), 0.1f, 8); if ((set & 6) == 2) k->v->speed = CLAMP(FL(get_i(REF(a[1]), "mPitch", NULL)), 0.1f, 8); }
static jobj *params(jthread *t, float sp_) { jobj *p = jnew(t, "android/media/PlaybackParams", "()V"); if (!p) return NULL; set_i(p, "mSet", NULL, 7); set_i(p, "mSpeed", NULL, FB(sp_)); set_i(p, "mPitch", NULL, FB(1)); return p; } N(at_gparams) { AT; r[0] = (u32)params(t, k->v->speed); }
N(at_smark) { AT; k->mark = (i32)a[1]; k->marked = false; r[0] = 0; } N(at_gmark) { AT; r[0] = (u32)k->mark; } N(at_sper) { AT; k->per = (i32)a[1]; k->next = at_pos(k) + a[1]; r[0] = 0; } N(at_gper) { AT; r[0] = (u32)k->per; } N(at_spos) { AT; if (k->stat) snd_reset(k->v, MIN(a[1], k->fill)); r[0] = 0; } N(at_gpos) { AT; r[0] = at_pos(k); } N(at_lat) { r[0] = 64; }
N(at_stamp) { AT; if (!k->v->on || !at_pos(k)) { r[0] = (u32)-3; return; } jarr *x = ARR(a[1]); if (x && x->len >= 2) { x->j[0] = at_pos(k); x->j[1] = (i64)now_us() * 1000; } r[0] = 0; }
N(at_loop) { AT; if (!k->stat) { r[0] = (u32)-3; return; } if ((i32)a[3]) { k->v->l0 = MIN(a[1], k->fill); k->v->l1 = MIN(a[2], k->fill); k->v->loops = (i32)a[3]; } else { k->v->loops = 0; k->v->l0 = 0; k->v->l1 = k->fill; } r[0] = 0; }
N(at_outrate) { r[0] = SND_RATE; } N(at_minbuf) { int ch = (int)a[1], fb = ch * (a[2] == 3 ? 1 : a[2] == 4 ? 4 : 2); r[0] = (u32)(MAX(a[0] / 16, 512u) * fb); }

/* ---- SoundPool ---- */
typedef struct { i16 *pcm; u32 frames, rate; int ch, id; } smp_t; typedef struct { voice_t *v; int id, smp, prio; bool held, autoh; } strm_t; typedef struct { node_t n; smp_t *s; int ns, max, nid; strm_t st[32]; } pool_t;
#define SPO pool_t *k = hp(REF(a[0]), "mNativeContext"); if (!k) return
N(sp_setup) { pool_t *k = kzalloc(sizeof *k); k->max = CLAMP((int)a[2], 1, 32); reg(t, &k->n, K_POOL, REF(a[1])); sp(REF(a[0]), "mNativeContext", k); r[0] = 0; }
N(sp_load) { SPO; NPE(a[1]); u32 n; u8 *d = slurp(t, REF(a[1]), J(a + 2), J(a + 4), &n); if (!d) return; smp_t s = {0}; s.pcm = dec_all(d, n, 6 << 20, &s.ch, &s.rate, &s.frames); if (!s.pcm) kprintf("sound: cannot read sample (%u bytes, %02x %02x %02x %02x)\n", n, n > 3 ? d[0] : 0, n > 3 ? d[1] : 0, n > 3 ? d[2] : 0, n > 3 ? d[3] : 0); kfree(d); s.id = ++k->nid; k->s = krealloc(k->s, (k->ns + 1) * sizeof s); k->s[k->ns++] = s; r[0] = (u32)s.id; post(t, "android/media/SoundPool", k->n.weak, 1, s.id, s.pcm ? 0 : (int)0x80000000); }
static void st_end(strm_t *s) { snd_free(s->v); s->v = NULL; s->id = 0; } static strm_t *st_find(pool_t *k, u32 id) { for (int i = 0; i < k->max; i++) if (k->st[i].id == (int)id && k->st[i].v) return &k->st[i]; return NULL; }
N(sp_unload) { SPO; for (int i = 0; i < k->ns; i++) if (k->s[i].id == (int)a[1]) { for (int j = 0; j < k->max; j++) if (k->st[j].v && k->st[j].smp == (int)a[1]) st_end(&k->st[j]); kfree(k->s[i].pcm); k->s[i] = k->s[--k->ns]; r[0] = 1; return; } }
N(sp_play) {
    SPO; smp_t *s = NULL; for (int i = 0; i < k->ns; i++) if (k->s[i].id == (int)a[1]) s = &k->s[i]; if (!s || !s->pcm) { r[0] = 0; return; } strm_t *f = NULL; for (int i = 0; i < k->max; i++) { strm_t *x = &k->st[i]; if (!x->v || x->v->done) { f = x; break; } } if (!f) for (int i = 0; i < k->max; i++) { strm_t *x = &k->st[i]; if (x->prio <= (int)a[4] && (!f || x->prio < f->prio || (x->prio == f->prio && x->id < f->id))) f = x; } if (!f) { r[0] = 0; return; }
    st_end(f); f->v = snd_clip(s->pcm, s->frames, s->ch, s->rate); if (!f->v) { r[0] = 0; return; } f->id = ++g_sess; f->smp = s->id; f->prio = (int)a[4]; f->held = f->autoh = false; f->v->vl = CLAMP(FL(a[2]), 0, 1); f->v->vr = CLAMP(FL(a[3]), 0, 1); f->v->loops = (i32)a[5]; f->v->speed = CLAMP(FL(a[6]), 0.1f, 8); snd_start(f->v); r[0] = (u32)f->id;
}
#define STR strm_t *s = st_find(k, a[1]); if (!s) return
N(sp_stop) { SPO; STR; st_end(s); } N(sp_pause) { SPO; STR; if (s->v->on) { snd_pause(s->v); s->held = true; } } N(sp_resume) { SPO; STR; if (s->held || s->autoh) { s->held = s->autoh = false; snd_start(s->v); } } N(sp_apause) { SPO; for (int i = 0; i < k->max; i++) if (k->st[i].v && k->st[i].v->on) { snd_pause(k->st[i].v); k->st[i].autoh = true; } } N(sp_aresume) { SPO; for (int i = 0; i < k->max; i++) if (k->st[i].v && k->st[i].autoh) { k->st[i].autoh = false; snd_start(k->st[i].v); } }
N(sp_loop) { SPO; STR; s->v->loops = (i32)a[2]; } N(sp_rate) { SPO; STR; s->v->speed = CLAMP(FL(a[2]), 0.1f, 8); } N(sp_prio) { SPO; STR; s->prio = (int)a[2]; } N(sp_vol) { SPO; STR; s->v->vl = CLAMP(FL(a[2]), 0, 1); s->v->vr = CLAMP(FL(a[3]), 0, 1); }
static void pool_free(pool_t *k) { for (int i = 0; i < k->max; i++) st_end(&k->st[i]); for (int i = 0; i < k->ns; i++) kfree(k->s[i].pcm); kfree(k->s); unreg(&k->n); kfree(k); } N(sp_release) { SPO; sp(REF(a[0]), "mNativeContext", NULL); pool_free(k); }

/* ---- MediaPlayer: a thread per player decodes a little ahead of what is heard ---- */
enum { M_IDLE, M_INIT, M_WORK, M_READY, M_PLAY, M_PAUSE, M_STOP, M_DONE, M_ERR };
typedef struct mp { node_t n; int st; u8 *d; u32 len; char url[1024]; dec_t *dec; voice_t *v; bool loop, th, waits; float vl, vr, speed; volatile bool quit, eof; volatile i32 seek; u32 from, pos0; volatile int ev; http_t *h; struct mp *nxt; int sess; const void *app; } mp_t;       /* ev: 1 prepared, 2 failed */
#define MP mp_t *k = hp(REF(a[0]), "mNativeContext"); if (!k) return
#define NEED(c) if (!(c)) { jthrow(t, "java/lang/IllegalStateException", "wrong state"); return; }
static bool mp_open(mp_t *k) { k->dec = dec_open(k->d, k->len); if (!k->dec) { kprintf("sound: format not supported (%u bytes)\n", k->len); return false; } k->v = snd_stream(MIN(k->dec->ch, 2), k->dec->rate, k->dec->rate / 2); if (!k->v) return false; k->v->notify = k->app; k->v->vl = k->vl; k->v->vr = k->vr; k->v->speed = k->speed; return true; }
static void mp_thread(void *x) {
    mp_t *k = x; if (k->waits) { bool ok = true; if (k->url[0]) { http_t *h = kzalloc(sizeof *h); strlcpy(h->url, k->url, sizeof h->url); h->max = 64 << 20; k->h = h; ok = !http_get(h) && h->status == 200; k->d = h->body; k->len = h->len; h->body = NULL; k->h = NULL; http_free(h); kfree(h); } if (!k->quit) ok = ok && mp_open(k); k->waits = false; k->ev = ok ? 1 : 2; if (k->app) wake(k->app); if (!ok) goto end; }
    i16 *b = kmalloc(1152 * 4 * 2); while (!k->quit && b) {
        i32 s = k->seek; if (s >= 0) { u32 at = (u32)((u64)s * k->dec->rate / 1000); if (k->dec->frames && at >= k->dec->frames) at = k->dec->frames - 1; k->dec->seek(k->dec, at); snd_drop(k->v); k->from = at; k->pos0 = (u32)(k->v->pos >> 32); k->eof = k->v->ending = false; if (k->seek == s) k->seek = -1; }
        if (!k->eof && snd_room(k->v) >= 1152) { int n = k->dec->read(k->dec, b, 1152); if (n > 0) snd_write(k->v, b, (u32)n); else if (k->loop && k->v->w != k->pos0) k->dec->seek(k->dec, 0); else k->eof = k->v->ending = true; continue; } wait_on(k->v, 100); }
    kfree(b);
end: k->th = false; wake(k);
}
static void mp_run(mp_t *k) { if (!k->th) { k->th = true; if (!thread_new("music", mp_thread, k, PRIO_WORK + 1, 65536)) k->th = false; } }
static void mp_reset(jthread *t, mp_t *k) { k->quit = true; if (k->h) k->h->cancel = true; for (int i = 0; k->th && i < 2000; i++) { if (k->v) wake(k->v); if (t) nap(t, k, 5); else { u32 f = irq_save(); if (k->th) wait_on(k, 5); irq_restore(f); } } snd_free(k->v); k->v = NULL; dec_close(k->dec); k->dec = NULL; kfree(k->d); k->d = NULL; k->url[0] = 0; k->quit = k->eof = k->loop = false; k->seek = -1; k->ev = 0; k->from = k->pos0 = 0; k->nxt = NULL; k->st = M_IDLE; }
N(mp_setup) { mp_t *k = kzalloc(sizeof *k); k->vl = k->vr = k->speed = 1; k->seek = -1; k->sess = ++g_sess; k->app = apk_wait_obj(t->vm); reg(t, &k->n, K_PLAYER, REF(a[1])); sp(REF(a[0]), "mNativeContext", k); }
static void mp_free(jthread *t, mp_t *k) { mp_reset(t, k); for (node_t *n = nodes; n; n = n->next) if (n->kind == K_PLAYER && ((mp_t *)n)->nxt == k) ((mp_t *)n)->nxt = NULL; unreg(&k->n); kfree(k); } N(mp_release) { MP; sp(REF(a[0]), "mNativeContext", NULL); mp_free(t, k); } N(mp_rst) { MP; mp_reset(t, k); }
N(mp_fd) { MP; NEED(k->st == M_IDLE); NPE(a[1]); k->d = slurp(t, REF(a[1]), J(a + 2), J(a + 4), &k->len); if (t->exc) return; if (!k->d || !k->len) { jthrow(t, "java/io/IOException", "setDataSourceFD failed.: status=0x80000000"); return; } k->st = M_INIT; }
N(mp_url) { MP; NEED(k->st == M_IDLE); NPE(a[2]); str_utf8(REF(a[2]), k->url, sizeof k->url); k->st = M_INIT; } N(mp_src) { jthrow(t, "java/lang/IllegalArgumentException", "This kind of media source is not supported"); }
N(mp_prep) { MP; NEED(k->st == M_INIT || k->st == M_STOP); if (k->st == M_STOP) { k->seek = 0; k->st = M_READY; mp_run(k); return; } k->st = M_WORK; if (k->url[0]) { k->waits = true; mp_run(k); while (k->waits && !*t->vm->stop) nap(t, k->app, 50); } else k->ev = mp_open(k) ? 1 : 2; if (k->ev != 1) { k->ev = 0; k->st = M_ERR; jthrow(t, "java/io/IOException", "Prepare failed.: status=0x1"); return; } k->ev = 0; k->st = M_READY; mp_run(k); post(t, "android/media/MediaPlayer", k->n.weak, 1, 0, 0); }
N(mp_prepa) { MP; NEED(k->st == M_INIT || k->st == M_STOP); if (k->st == M_STOP) { k->seek = 0; k->ev = 1; k->st = M_WORK; if (k->app) wake(k->app); mp_run(k); return; } k->st = M_WORK; k->waits = true; mp_run(k); }
static void mp_begin(mp_t *k) { if (k->st == M_DONE) { k->seek = 0; k->eof = false; k->v->ending = false; k->v->done = false; wake(k->v); } k->st = M_PLAY; k->v->ending = k->eof; mp_run(k); snd_start(k->v); }
N(mp_start) { MP; if (k->st != M_READY && k->st != M_PLAY && k->st != M_PAUSE && k->st != M_DONE) { k->st = M_ERR; post(t, "android/media/MediaPlayer", k->n.weak, 100, -38, 0); return; } if (k->st != M_PLAY) mp_begin(k); } N(mp_pause) { MP; if (k->st == M_PLAY) { snd_pause(k->v); k->st = M_PAUSE; } } N(mp_stop) { MP; if (k->v) snd_pause(k->v); if (k->st > M_WORK && k->st != M_ERR) k->st = M_STOP; }
static u32 mp_ms(mp_t *k) { if (!k->dec || !k->v) return 0; if (k->seek >= 0) return (u32)k->seek; u32 f = k->from + ((u32)(k->v->pos >> 32) - k->pos0); if (k->dec->frames) f = k->loop ? f % k->dec->frames : MIN(f, k->dec->frames); return (u32)((u64)f * 1000 / k->dec->rate); }
N(mp_seek) { MP; NEED(k->dec); k->seek = MAX((i32)a[1], 0); if (k->st == M_DONE) k->st = M_PAUSE; k->v->done = false; mp_run(k); wake(k->v); if (k->st == M_PLAY && !k->v->on) snd_start(k->v); post(t, "android/media/MediaPlayer", k->n.weak, 4, 0, 0); } N(mp_pos) { MP; r[0] = mp_ms(k); } N(mp_dur) { MP; r[0] = k->dec && k->dec->frames ? (u32)((u64)k->dec->frames * 1000 / k->dec->rate) : (u32)-1; } N(mp_isp) { MP; r[0] = k->st == M_PLAY; }
N(mp_sloop) { MP; k->loop = a[1]; } N(mp_gloop) { MP; r[0] = k->loop; } N(mp_vol) { MP; k->vl = CLAMP(FL(a[1]), 0, 1); k->vr = CLAMP(FL(a[2]), 0, 1); if (k->v) { k->v->vl = k->vl; k->v->vr = k->vr; } } N(mp_sess) { MP; r[0] = (u32)k->sess; } N(mp_ssess) { MP; k->sess = (int)a[1]; }
N(mp_sparam) { MP; NPE(a[1]); k->speed = CLAMP(FL(get_i(REF(a[1]), "mSpeed", NULL)), 0.1f, 8); if (k->v) k->v->speed = k->speed; } N(mp_gparam) { MP; r[0] = (u32)params(t, k->speed); } N(mp_next) { MP; k->nxt = a[1] ? hp(REF(a[1]), "mNativeContext") : NULL; }

/* ---- ToneGenerator: short telephone tones, made once and repeated ---- */
typedef struct { node_t n; voice_t *v; i16 *pcm; float vol; } tg_t;
#define TG tg_t *k = hp(REF(a[0]), "mNativeContext"); if (!k) return
static void tg_quiet(tg_t *k) { snd_free(k->v); k->v = NULL; kfree(k->pcm); k->pcm = NULL; } N(tg_setup) { tg_t *k = kzalloc(sizeof *k); k->vol = CLAMP((int)a[2], 0, 100) / 100.0f; reg(t, &k->n, K_TONE, NULL); sp(REF(a[0]), "mNativeContext", k); }
N(tg_start) {
    TG; int ty = (int)a[1], ms = (int)a[2]; static const u16 Rw[] = { 941, 697, 697, 697, 770, 770, 770, 852, 852, 852, 941, 941, 697, 770, 852, 941 }, Cl[] = { 1336, 1209, 1336, 1477, 1209, 1336, 1477, 1209, 1336, 1477, 1209, 1477, 1633, 1633, 1633, 1633 };
    static const struct { u8 t; u16 f1, f2, on, off; i8 rep; } P[] = { { 16, 425, 0, 1000, 0, -1 }, { 17, 425, 0, 500, 500, -1 }, { 18, 425, 0, 200, 200, -1 }, { 19, 425, 0, 200, 0, 0 }, { 20, 425, 0, 200, 200, 2 }, { 21, 1400, 950, 660, 1000, -1 }, { 22, 425, 0, 200, 600, -1 }, { 23, 425, 0, 1000, 4000, -1 }, { 24, 400, 1200, 40, 0, 0 }, { 25, 1200, 0, 100, 100, 1 }, { 26, 300, 500, 400, 0, 0 }, { 27, 400, 1200, 200, 0, 0 }, { 28, 400, 1200, 40, 200, 1 } };
    int f1 = 1150, f2 = 770, on = 200, off = 100, rep = 0; if (ty >= 0 && ty < 16) { f1 = Rw[ty]; f2 = Cl[ty]; on = 1000; off = 0; rep = -1; } else for (int i = 0; i < ARRAY_LEN(P); i++) if (P[i].t == ty) { f1 = P[i].f1; f2 = P[i].f2; on = P[i].on; off = P[i].off; rep = P[i].rep; }
    tg_quiet(k); u32 n = (u32)(on + off) * 16, m = (u32)on * 16; k->pcm = kzalloc(n * 2 + 4); if (!k->pcm) return; for (u32 i = 0; i < m; i++) { float e = MIN(i, 40u) / 40.0f; if (off || rep >= 0) { if (m - i < 40) e *= (m - i) / 40.0f; } k->pcm[i] = (i16)((sinf((float)fmod(i * 6.283185307 * f1 / 16000, 6.283185307)) + (f2 ? sinf((float)fmod(i * 6.283185307 * f2 / 16000, 6.283185307)) : 0)) * (f2 ? 7000 : 12000) * e); }
    k->v = snd_clip(k->pcm, n, 1, 16000); if (!k->v) return; k->v->vl = k->v->vr = k->vol; if (ms >= 0) { u32 want = (u32)ms * 16; if (rep >= 0 || want < n) { if (want < n) k->v->l1 = k->v->frames = MAX(want, 16u); k->v->loops = MAX(rep, 0); } else k->v->loops = (int)((want + n - 1) / n) - 1; } else k->v->loops = rep; snd_start(k->v); r[0] = 1;
}
N(tg_stop) { TG; tg_quiet(k); } N(tg_release) { TG; sp(REF(a[0]), "mNativeContext", NULL); tg_quiet(k); unreg(&k->n); kfree(k); } N(tg_sess) { r[0] = 1; }

/* ---- what the mixer and the music threads report, handed to Java by the main message queue ---- */
bool media_poll(jthread *t) {
    for (node_t *n = nodes; n; n = n->next) {
        if (n->vm != t->vm) continue;
        if (n->kind == K_PLAYER) { mp_t *k = (mp_t *)n; int e = k->ev; if (e) { k->ev = 0; if (e == 1) { k->st = M_READY; post(t, "android/media/MediaPlayer", n->weak, 1, 0, 0); } else { k->st = M_ERR; post(t, "android/media/MediaPlayer", n->weak, 100, 1, (int)0x80000000); } return true; }
            if (k->st == M_PLAY && k->v && k->v->done && k->seek < 0) { k->st = M_DONE; if (k->nxt && k->nxt->st == M_READY) { mp_begin(k->nxt); post(t, "android/media/MediaPlayer", k->nxt->n.weak, 200, 2, 0); } post(t, "android/media/MediaPlayer", n->weak, 2, 0, 0); return true; } }
        else if (n->kind == K_TRACK) { at_t *k = (at_t *)n; u32 p = at_pos(k); if (k->mark > 0 && !k->marked && (i32)(p - (u32)k->mark) >= 0) { k->marked = true; post(t, "android/media/AudioTrack", n->weak, 3, 0, 0); return true; } if (k->per > 0 && (i32)(p - k->next) >= 0) { k->next += (u32)k->per; post(t, "android/media/AudioTrack", n->weak, 4, 0, 0); return true; } }
    } return false;
}
u32 media_wait(jvm *vm, u32 w) { for (node_t *n = nodes; n; n = n->next) if (n->vm == vm && n->kind == K_TRACK && ((at_t *)n)->v->on && (((at_t *)n)->per > 0 || (((at_t *)n)->mark > 0 && !((at_t *)n)->marked))) w = MIN(w, 15u); return w; }
void media_end(jvm *vm) { for (;;) { node_t *n = nodes; while (n && n->vm != vm) n = n->next; if (!n) return; n->weak = NULL; switch (n->kind) { case K_TRACK: at_free((at_t *)n); break; case K_POOL: pool_free((pool_t *)n); break; case K_PLAYER: mp_free(NULL, (mp_t *)n); break; default: tg_quiet((tg_t *)n); unreg(n); kfree(n); } } }
N(nop) { } N(zero) { r[0] = r[1] = 0; } N(one) { r[0] = 1; } N(as_sess) { r[0] = (u32)++g_sess; } N(as_frames) { r[0] = SND_BLOCK; } N(as_lat) { r[0] = 64; } N(as_vol) { r[0] = (u32)(g_volume * 15 + 50) / 100; } N(as_dev) { r[0] = 2; } N(as_one) { r[0] = FB(1); } N(as_str) { r[0] = (u32)str_new8(t, ""); }
extern void conf_set_int(const char *k, int v); N(phone_vol) { if ((i32)a[0] >= 0) { g_volume = CLAMP((int)a[0], 0, 15) * 100 / 15; conf_set_int("volume", g_volume); } r[0] = (u32)(g_volume * 15 + 50) / 100; }
#define A_T "android/media/AudioTrack"
#define S_P "android/media/SoundPool"
#define M_P "android/media/MediaPlayer"
#define T_G "android/media/ToneGenerator"
#define A_S "android/media/AudioSystem"
static const natdef_j T[] = {
    { A_T, "native_setup", at_setup }, { A_T, "native_finalize", at_release }, { A_T, "native_release", at_release }, { A_T, "native_start", at_start }, { A_T, "native_stop", at_stop }, { A_T, "native_pause", at_pause }, { A_T, "native_flush", at_flush }, { A_T, "native_write_byte", at_wb }, { A_T, "native_write_short", at_ws }, { A_T, "native_write_float", at_wf }, { A_T, "native_reload_static", at_reload }, { A_T, "native_get_native_frame_count", at_frames }, { A_T, "native_setVolume", at_vol }, { A_T, "native_set_playback_rate", at_srate }, { A_T, "native_get_playback_rate", at_grate }, { A_T, "native_set_playback_params", at_params }, { A_T, "native_get_playback_params", at_gparams },
    { A_T, "native_set_marker_pos", at_smark }, { A_T, "native_get_marker_pos", at_gmark }, { A_T, "native_set_pos_update_period", at_sper }, { A_T, "native_get_pos_update_period", at_gper }, { A_T, "native_set_position", at_spos }, { A_T, "native_get_position", at_gpos }, { A_T, "native_get_latency", at_lat }, { A_T, "native_get_timestamp", at_stamp }, { A_T, "native_set_loop", at_loop }, { A_T, "native_get_output_sample_rate", at_outrate }, { A_T, "native_get_min_buff_size", at_minbuf }, { A_T, "native_attachAuxEffect", zero }, { A_T, "native_setAuxEffectSendLevel", zero }, { A_T, "native_setOutputDevice", one }, { A_T, "native_getRoutedDeviceId", zero }, { A_T, "native_enableDeviceCallback", nop }, { A_T, "native_disableDeviceCallback", nop },
    { S_P, "native_setup", sp_setup }, { S_P, "native_release", sp_release }, { S_P, "_load", sp_load }, { S_P, "unload", sp_unload }, { S_P, "_play", sp_play }, { S_P, "stop", sp_stop }, { S_P, "pause", sp_pause }, { S_P, "resume", sp_resume }, { S_P, "autoPause", sp_apause }, { S_P, "autoResume", sp_aresume }, { S_P, "setLoop", sp_loop }, { S_P, "setRate", sp_rate }, { S_P, "setPriority", sp_prio }, { S_P, "_setVolume", sp_vol },
    { M_P, "native_init", nop }, { M_P, "native_setup", mp_setup }, { M_P, "native_finalize", mp_release }, { M_P, "_release", mp_release }, { M_P, "_reset", mp_rst }, { M_P, "_setDataSource(Ljava/io/FileDescriptor;JJ)V", mp_fd }, { M_P, "_setDataSource(Landroid/media/MediaDataSource;)V", mp_src }, { M_P, "nativeSetDataSource", mp_url }, { M_P, "_prepare", mp_prep }, { M_P, "prepareAsync", mp_prepa }, { M_P, "_start", mp_start }, { M_P, "_pause", mp_pause }, { M_P, "_stop", mp_stop }, { M_P, "seekTo", mp_seek }, { M_P, "getCurrentPosition", mp_pos }, { M_P, "getDuration", mp_dur }, { M_P, "isPlaying", mp_isp }, { M_P, "setLooping", mp_sloop }, { M_P, "isLooping", mp_gloop }, { M_P, "_setVolume", mp_vol }, { M_P, "getAudioSessionId", mp_sess }, { M_P, "setAudioSessionId", mp_ssess },
    { M_P, "setPlaybackParams", mp_sparam }, { M_P, "getPlaybackParams", mp_gparam }, { M_P, "setNextMediaPlayer", mp_next }, { M_P, "getVideoWidth", zero }, { M_P, "getVideoHeight", zero }, { M_P, "_setVideoSurface", nop }, { M_P, "_setAudioStreamType", nop }, { M_P, "_getAudioStreamType", zero }, { M_P, "setParameter", one }, { M_P, "attachAuxEffect", nop }, { M_P, "_setAuxEffectSendLevel", nop }, { M_P, "native_invoke", zero }, { M_P, "native_getMetadata", zero }, { M_P, "native_setMetadataFilter", zero }, { M_P, "native_pullBatteryData", zero }, { M_P, "native_setRetransmitEndpoint", zero },
    { T_G, "native_setup", tg_setup }, { T_G, "native_finalize", tg_release }, { T_G, "release", tg_release }, { T_G, "startTone", tg_start }, { T_G, "stopTone", tg_stop }, { T_G, "getAudioSessionId", tg_sess },
    { A_S, "checkAudioFlinger", zero }, { A_S, "getPrimaryOutputSamplingRate", at_outrate }, { A_S, "getPrimaryOutputFrameCount", as_frames }, { A_S, "getOutputLatency", as_lat }, { A_S, "newAudioSessionId", as_sess }, { A_S, "getStreamVolumeIndex", as_vol }, { A_S, "getDevicesForStream", as_dev }, { A_S, "getMasterVolume", as_one }, { A_S, "getParameters", as_str }, { A_S, "isStreamActive", zero }, { A_S, "isStreamActiveRemotely", zero }, { A_S, "isSourceActive", zero }, { A_S, "isMicrophoneMuted", zero }, { A_S, "getMasterMute", zero }, { A_S, "native_register_dynamic_policy_callback", nop }, { A_S, "listAudioPorts", zero }, { A_S, "listAudioPatches", zero }, { A_S, "getDeviceConnectionState", zero }, { A_S, "getForceUse", zero }, { A_S, "setParameters", zero },
    { "android/media/JetPlayer", "native_setup", zero }, { "sansas/app/Native", "volume", phone_vol },
};
void nat_snd_init(void) { nat_register(T, ARRAY_LEN(T)); }
