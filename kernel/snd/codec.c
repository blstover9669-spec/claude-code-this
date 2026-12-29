/* Sound files: WAV here; OGG Vorbis and MP3 through the public-domain decoders in third_party/audio. */
#include "snd.h"
#include "../../third_party/audio/dr_mp3.h"
typedef struct { char *alloc_buffer; int alloc_buffer_length_in_bytes; } ogg_mem; typedef struct stb_vorbis stb_vorbis; typedef struct { unsigned int sample_rate; int channels; unsigned int setup_memory_required, setup_temp_memory_required, temp_memory_required; int max_frame_size; } ogg_info;
stb_vorbis *stb_vorbis_open_memory(const unsigned char *d, int n, int *err, const ogg_mem *m); ogg_info stb_vorbis_get_info(stb_vorbis *f); int stb_vorbis_get_samples_short_interleaved(stb_vorbis *f, int ch, short *b, int shorts); int stb_vorbis_seek(stb_vorbis *f, unsigned int s); unsigned int stb_vorbis_stream_length_in_samples(stb_vorbis *f); void stb_vorbis_close(stb_vorbis *f);

/* ---- WAV ---- */
static int law(int a, bool u) { if (u) { a = ~a & 255; int m = (((a & 15) << 3) + 0x84) << ((a >> 4) & 7); return a & 128 ? 0x84 - m : m - 0x84; } a ^= 0x55; int m = (a & 15) << 4, e = (a >> 4) & 7; m = e ? (m + 0x108) << (e - 1) : m + 8; return a & 128 ? m : -m; }
static int wav_read(dec_t *w, i16 *o, int n) {
    int b = w->bits / 8 * w->ch, k = (int)MIN((u32)n, (w->n - w->pos) / b), c = MIN(w->ch, 2); const u8 *p = w->d + w->pos;
    for (int i = 0; i < k; i++) for (int j = 0; j < w->ch; j++, p += w->bits / 8) { int v; if (w->fmt == 3) { float f; memcpy(&f, p, 4); v = (int)(CLAMP(f, -1, 1) * 32767); } else if (w->fmt == 6 || w->fmt == 7) v = law(*p, w->fmt == 7); else v = w->bits == 8 ? (*p - 128) << 8 : (i16)(p[w->bits / 8 - 2] | p[w->bits / 8 - 1] << 8); if (j < c) *o++ = (i16)v; }
    w->pos += k * b; return k;
}
static bool wav_seek(dec_t *w, u32 f) { w->pos = MIN(f, w->frames) * (w->bits / 8 * w->ch); return true; } static void none(dec_t *d) { (void)d; }
/* IMA ADPCM is unpacked completely when the file is opened */
static const i16 STEP[89] = { 7,8,9,10,11,12,13,14,16,17,19,21,23,25,28,31,34,37,41,45,50,55,60,66,73,80,88,97,107,118,130,143,157,173,190,209,230,253,279,307,337,371,408,449,494,544,598,658,724,796,876,963,1060,1166,1282,1411,1552,1707,1878,2066,2272,2499,2749,3024,3327,3660,4026,4428,4871,5358,5894,6484,7132,7845,8630,9493,10442,11487,12635,13899,15289,16818,18500,20350,22385,24623,27086,29794,32767 };
static int ima(int c, int *p, int *x) { static const i8 I[8] = { -1, -1, -1, -1, 2, 4, 6, 8 }; int s = STEP[*x], d = s >> 3; if (c & 1) d += s >> 2; if (c & 2) d += s >> 1; if (c & 4) d += s; *p = CLAMP(*p + (c & 8 ? -d : d), -32768, 32767); *x = CLAMP(*x + I[c & 7], 0, 88); return *p; }
static bool ima_all(dec_t *w) {
    int ch = w->ch, B = w->block; if (ch > 2 || B < 8 * ch) return false; u32 per = (u32)(B - 4 * ch) * 2 / ch + 1, nb = (w->n + B - 1) / B; i16 *o = kmalloc((size_t)nb * per * ch * 2 + 64); if (!o) return false; u32 f = 0;
    for (u32 b = 0; b < nb; b++) { const u8 *p = w->d + b * B, *e = w->d + MIN((b + 1) * B, w->n); int pr[2], ix[2]; if (p + 4 * ch > e) break; for (int c = 0; c < ch; c++, p += 4) { pr[c] = (i16)(p[0] | p[1] << 8); ix[c] = MIN(p[2], 88); o[f * ch + c] = (i16)pr[c]; } f++; while (p + 4 * ch <= e) { for (int c = 0; c < ch; c++) for (int i = 0; i < 8; i++) o[(f + i) * ch + c] = (i16)ima(p[c * 4 + i / 2] >> (i & 1 ? 4 : 0) & 15, &pr[c], &ix[c]); p += 4 * ch; f += 8; } }
    w->mem = o; w->d = (u8 *)o; w->n = f * ch * 2; w->fmt = 1; w->bits = 16; return true;
}
static dec_t *wav_open(const u8 *d, u32 n) {
    dec_t *w = kzalloc(sizeof *w); if (!w) return NULL; u32 p = 12; bool data = false; w->kind = "WAV"; w->read = wav_read; w->seek = wav_seek; w->close = none;
    while (p + 8 <= n && !data) { u32 l = *(const u32 *)(d + p + 4); const u8 *q = d + p + 8; if (!memcmp(d + p, "fmt ", 4) && p + 24 <= n) { w->fmt = *(const u16 *)q; w->ch = *(const u16 *)(q + 2); w->rate = *(const u32 *)(q + 4); w->block = *(const u16 *)(q + 12); w->bits = *(const u16 *)(q + 14); if (w->fmt == 0xFFFE && l >= 26 && p + 34 <= n) w->fmt = *(const u16 *)(q + 24); } else if (!memcmp(d + p, "data", 4)) { w->d = q; w->n = MIN(l, n - p - 8); data = true; } if (l > n) break; p += 8 + l + (l & 1); }
    bool ok = data && w->ch >= 1 && w->ch <= 8 && w->rate >= 1000 && w->rate <= 384000; if (ok && w->fmt == 0x11) ok = ima_all(w); else if (ok) ok = (w->fmt == 1 && (w->bits == 8 || w->bits == 16 || w->bits == 24 || w->bits == 32)) || (w->fmt == 3 && w->bits == 32) || ((w->fmt == 6 || w->fmt == 7) && w->bits == 8);
    if (!ok) { kfree(w->mem); kfree(w); return NULL; } w->frames = w->n / (w->bits / 8 * w->ch); return w;
}
/* ---- OGG ---- */
static int ogg_read(dec_t *d, i16 *o, int n) { int c = MIN(d->ch, 2); return stb_vorbis_get_samples_short_interleaved(d->st, c, o, n * c); } static bool ogg_seek(dec_t *d, u32 f) { return stb_vorbis_seek(d->st, f); } static void ogg_close(dec_t *d) { stb_vorbis_close(d->st); }
static dec_t *ogg_open(const u8 *p, u32 n) {
    for (int sz = 400 << 10; sz <= 6400 << 10; sz *= 4) { ogg_mem m = { kmalloc(sz), sz }; if (!m.alloc_buffer) return NULL; int e = 0; stb_vorbis *f = stb_vorbis_open_memory(p, (int)n, &e, &m); if (f) { ogg_info i = stb_vorbis_get_info(f); dec_t *d = kzalloc(sizeof *d); d->kind = "OGG"; d->st = f; d->mem = m.alloc_buffer; d->ch = i.channels; d->rate = i.sample_rate; d->frames = stb_vorbis_stream_length_in_samples(f); d->read = ogg_read; d->seek = ogg_seek; d->close = ogg_close; return d; } kfree(m.alloc_buffer); if (e != 3) return NULL; }       /* 3: out of memory */
    return NULL;
}
/* ---- MP3 ---- */
static int mp3_read(dec_t *d, i16 *o, int n) { return (int)ma_dr_mp3_read_pcm_frames_s16(d->st, n, o); } static bool mp3_seek(dec_t *d, u32 f) { return ma_dr_mp3_seek_to_pcm_frame(d->st, f); } static void mp3_close(dec_t *d) { ma_dr_mp3_uninit(d->st); kfree(d->st); }
static dec_t *mp3_open(const u8 *p, u32 n) { ma_dr_mp3 *m = kzalloc(sizeof *m); if (!m) return NULL; if (!ma_dr_mp3_init_memory(m, p, n, NULL)) { kfree(m); return NULL; } dec_t *d = kzalloc(sizeof *d); d->kind = "MP3"; d->st = m; d->ch = (int)m->channels; d->rate = m->sampleRate; d->frames = (u32)ma_dr_mp3_get_pcm_frame_count(m); d->read = mp3_read; d->seek = mp3_seek; d->close = mp3_close; if (!d->frames) { dec_close(d); return NULL; } return d; }

dec_t *dec_open(const u8 *d, u32 n) {
    if (n < 16) return NULL; if (!memcmp(d, "RIFF", 4) && !memcmp(d + 8, "WAVE", 4)) return wav_open(d, n); if (!memcmp(d, "OggS", 4)) return ogg_open(d, n); if (!memcmp(d, "ID3", 3) || (d[0] == 0xFF && (d[1] & 0xE0) == 0xE0 && (d[1] & 6) == 2)) return mp3_open(d, n); return NULL;
}
void dec_close(dec_t *d) { if (!d) return; d->close(d); kfree(d->mem); kfree(d); }
i16 *dec_all(const u8 *b, u32 n, u32 max, int *ch, u32 *rate, u32 *frames) {
    dec_t *d = dec_open(b, n); if (!d) return NULL; int c = MIN(d->ch, 2); u32 cap = MIN(d->frames ? d->frames + 16 : 65536, max), k = 0; i16 *o = kmalloc(cap * c * 2 + 16);
    while (o) { if (k == cap) { if (cap >= max) break; cap = MIN(cap * 2, max); i16 *q = krealloc(o, cap * c * 2 + 16); if (!q) break; o = q; } int r = d->read(d, o + k * c, (int)MIN(cap - k, 4096u)); if (r <= 0) break; k += (u32)r; }
    *ch = c; *rate = d->rate; *frames = k; dec_close(d); if (o && !k) { kfree(o); o = NULL; } return o;
}
