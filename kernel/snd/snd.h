/* Sound: a software mixer feeding the sound card, and readers for WAV, OGG and MP3. */
#pragma once
#include "../core/k.h"

/* ---- mixer ---- */
typedef struct voice {
    const i16 *pcm; u32 frames; int ch; u32 rate; volatile float speed, vl, vr; volatile int loops; u32 l0, l1;      /* a clip; loops: extra rounds of l0..l1, -1 = forever */
    i16 *ring; u32 cap; volatile u32 w; volatile bool ending;                                    /* a stream: a ring filled by snd_write */
    volatile u64 pos; volatile bool on, done; float gl, gr; volatile u32 played;                 /* pos: 32.32 frames; done: reached its end */
    int tone, freq; u32 left; float ph; const void *notify;                                      /* a tone; notify is woken at the end and when a ring drains */
} voice_t;
voice_t *snd_clip(const i16 *pcm, u32 frames, int ch, u32 rate);        /* pcm must stay until snd_free */
voice_t *snd_stream(int ch, u32 rate, u32 frames);
void     snd_start(voice_t *v);
void     snd_pause(voice_t *v);
u32      snd_room(voice_t *v);                                          /* frames that fit now */
u32      snd_write(voice_t *v, const i16 *pcm, u32 frames);             /* returns frames taken */
void     snd_drop(voice_t *v);                                          /* throw away what was not played */
void     snd_free(voice_t *v);
void     snd_mix(i16 *out, int frames);
void     snd_reset(voice_t *v, u32 frame);

/* ---- the card, used by the mixer thread only ---- */
#define SND_RATE 48000
#define SND_BLOCK 512
bool card_init(void);
bool card_room(void);                                                   /* time to queue another block? */
i16 *card_block(void);
void card_queue(void);
void card_stop(void);
extern char card_irq;                                                   /* woken when a block was played */

/* ---- file formats ---- */
typedef struct dec {
    int ch; u32 rate, frames; const char *kind;                         /* frames 0 = unknown */
    int (*read)(struct dec *d, i16 *out, int frames); bool (*seek)(struct dec *d, u32 frame); void (*close)(struct dec *d);
    const u8 *d; u32 n, pos; int fmt, bits, block; void *st, *mem;
} dec_t;
dec_t *dec_open(const u8 *d, u32 n);                                    /* d must stay until dec_close; NULL = not a format we know */
void   dec_close(dec_t *d);
i16   *dec_all(const u8 *d, u32 n, u32 max, int *ch, u32 *rate, u32 *frames);      /* kmalloc'd */
