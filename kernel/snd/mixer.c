/* The mixer: every sound is a voice; a thread above all others mixes them into blocks for the card.
 * There is one processor and the mixer never waits while mixing, so other threads can change voices freely. */
#include "snd.h"
#include "../drv/drv.h"
static voice_t *vo[64]; static bool ready; static char kick; int g_volume = 60;

bool snd_ready(void) { return ready; }
static void ended(voice_t *v) { v->on = false; v->done = true; if (v->notify) wake(v->notify); wake(v); }
static void mix_tone(voice_t *v, i32 *a, int n, float g) {
    static u32 noise = 1; float st = (float)v->freq / SND_RATE;
    for (int i = 0; i < n && v->left; i++, v->left--) {
        float s; if (v->tone == 2) { if ((v->ph += st) >= 1 || !v->played) { v->ph -= floorf(v->ph); noise = noise * 1103515245 + 12345; } s = ((noise >> 16) & 0x7FFF) / 16384.0f - 1; } else { v->ph += st; if (v->ph >= 1) v->ph -= 1; s = v->tone == 1 ? (v->ph < 0.5f ? 0.5f : -0.5f) : sinf(v->ph * 6.2831853f); }
        float e = MIN(v->played, 240u) / 240.0f; if (v->left < 480) e *= v->left / 480.0f; i32 x = (i32)(s * e * g * v->vl * 24000); a[2 * i] += x; a[2 * i + 1] += x; v->played++;
    } if (!v->left) ended(v);
}
static void mix_voice(voice_t *v, i32 *a, int n, float g) {
    float L = v->vl * g * 256, Rr = (v->ch > 1 ? v->vr : v->vr) * g * 256, dl = (L - v->gl) / n, dr = (Rr - v->gr) / n, gl = v->gl, gr = v->gr; u64 step = (u64)((double)v->rate * v->speed / SND_RATE * 4294967296.0), p = v->pos; int c = v->ch, i = 0; const i16 *s = v->ring ? v->ring : v->pcm;
    for (; i < n; i++, p += step) {
        u32 f = (u32)(p >> 32), k = (u32)p >> 18, f1; i32 x, y;                               /* k: 14-bit fraction */
        if (v->ring) { if ((i32)(v->w - f) <= 0) { if (v->ending) { v->pos = p; ended(v); return; } break; } f1 = (i32)(v->w - f) > 1 ? f + 1 : f; f &= v->cap - 1; f1 &= v->cap - 1; }
        else { while (f >= v->l1) { if (!v->loops || v->l1 <= v->l0) { v->pos = p; ended(v); return; } if (v->loops > 0) v->loops--; p -= (u64)(v->l1 - v->l0) << 32; f = (u32)(p >> 32); } f1 = f + 1 < v->l1 ? f + 1 : v->loops ? v->l0 : f; }
        if (c == 1) { x = s[f]; x += ((s[f1] - x) * (i32)k) >> 14; y = x; } else { x = s[2 * f]; x += ((s[2 * f1] - x) * (i32)k) >> 14; y = s[2 * f + 1]; y += ((s[2 * f1 + 1] - y) * (i32)k) >> 14; }
        gl += dl; gr += dr; a[2 * i] += (x * (i32)gl) >> 8; a[2 * i + 1] += (y * (i32)gr) >> 8;
    }
    v->gl = gl; v->gr = gr; v->pos = p; if (v->ring) wake(v);
}
void snd_mix(i16 *out, int n) {
    static i32 a[SND_BLOCK * 2]; memset(a, 0, n * 8); float g = g_volume / 100.0f; g *= g; for (int i = 0; i < ARRAY_LEN(vo); i++) { voice_t *v = vo[i]; if (!v || !v->on) continue; if (v->tone >= 0) mix_tone(v, a, n, g); else mix_voice(v, a, n, g); }
    for (int i = 0; i < n * 2; i++) out[i] = (i16)CLAMP(a[i], -32768, 32767);
}
static bool playing(void) { for (int i = 0; i < ARRAY_LEN(vo); i++) if (vo[i] && vo[i]->on) return true; return false; }
static void snd_thread(void *arg) {
    (void)arg; int quiet = 0; bool run = false;
    for (;;) {
        u32 f = irq_save(); if (!run && !playing()) { wait_on(&kick, 0); irq_restore(f); continue; } irq_restore(f);
        while (card_room()) { quiet = playing() ? 0 : quiet + 1; snd_mix(card_block(), SND_BLOCK); card_queue(); run = true; for (int i = 0; i < ARRAY_LEN(vo); i++) if (vo[i] && vo[i]->tone >= 0 && vo[i]->done) { voice_t *v = vo[i]; vo[i] = NULL; kfree(v); } }
        if (quiet > SND_RATE / SND_BLOCK) { card_stop(); run = false; quiet = 0; continue; }                    /* a second of silence: let the card rest */
        wait_on(&card_irq, 6);
    }
}
void snd_init(void) { if (ready || !card_init()) return; ready = true; thread_new("sound", snd_thread, NULL, PRIO_NET + 1, 16384); }

static voice_t *add(voice_t *v) { u32 f = irq_save(); for (int i = 0; i < ARRAY_LEN(vo); i++) if (!vo[i]) { vo[i] = v; irq_restore(f); return v; } irq_restore(f); kfree(v->ring); kfree(v); return NULL; }
static voice_t *fresh(int ch, u32 rate) { voice_t *v = kzalloc(sizeof *v); if (!v) return NULL; v->ch = ch; v->rate = CLAMP(rate, 1000u, 192000u); v->speed = v->vl = v->vr = 1; v->tone = -1; return v; }
voice_t *snd_clip(const i16 *pcm, u32 frames, int ch, u32 rate) { voice_t *v = fresh(ch, rate); if (!v) return NULL; v->pcm = pcm; v->frames = v->l1 = frames; return add(v); }
voice_t *snd_stream(int ch, u32 rate, u32 frames) { voice_t *v = fresh(ch, rate); if (!v) return NULL; v->cap = 1024; while (v->cap < frames) v->cap *= 2; v->ring = kmalloc(v->cap * ch * 2); if (!v->ring) { kfree(v); return NULL; } return add(v); }
void snd_start(voice_t *v) { if (!v) return; if (!v->on) { float g = g_volume / 100.0f; g *= g * 256; v->gl = v->vl * g; v->gr = v->vr * g; } v->done = false; v->on = true; wake(&kick); if (!ready) { v->on = false; v->done = true; if (v->notify) wake(v->notify); } }
void snd_pause(voice_t *v) { if (v) v->on = false; }
u32 snd_room(voice_t *v) { i32 used = (i32)(v->w - (u32)(v->pos >> 32)); return v->cap - (u32)MAX(used, 0); }
u32 snd_write(voice_t *v, const i16 *pcm, u32 n) { u32 room = snd_room(v); if (n > room) n = room; u32 at = v->w & (v->cap - 1), k = MIN(n, v->cap - at); memcpy(v->ring + at * v->ch, pcm, k * v->ch * 2); if (n > k) memcpy(v->ring, pcm + k * v->ch, (n - k) * v->ch * 2); barrier(); if ((i32)(v->w - (u32)(v->pos >> 32)) < 0) { u32 f = irq_save(); v->pos = (u64)v->w << 32; irq_restore(f); } v->w += n; return n; }
void snd_drop(voice_t *v) { u32 f = irq_save(); v->pos = (u64)v->w << 32; irq_restore(f); }
void snd_reset(voice_t *v, u32 frame) { u32 f = irq_save(); v->pos = (u64)frame << 32; v->done = false; irq_restore(f); }
void snd_free(voice_t *v) { if (!v) return; u32 f = irq_save(); v->on = false; for (int i = 0; i < ARRAY_LEN(vo); i++) if (vo[i] == v) vo[i] = NULL; irq_restore(f); kfree(v->ring); kfree(v); }
void snd_tone(int freq, int ms, int kind) { if (!ready || ms <= 0) return; voice_t *v = fresh(1, SND_RATE); if (!v) return; v->tone = CLAMP(kind, 0, 2); v->freq = CLAMP(freq, 20, 20000); v->left = (u32)MIN(ms, 20000) * (SND_RATE / 1000); if (!add(v)) return; v->on = true; wake(&kick); }
