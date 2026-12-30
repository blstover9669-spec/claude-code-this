/* Pages packed with Brotli ("Content-Encoding: br"). */
#include "net.h"
#include "../../third_party/brotli/brotli/decode.h"
int unbrotli(const u8 *in, u32 n, u8 **out, u32 max) {                                    /* allocates; returns the length or -1 */
    BrotliDecoderState *s = BrotliDecoderCreateInstance(NULL, NULL, NULL); u32 cap = MIN(MAX(n * 4, 8192u), max), len = 0; u8 *o = s ? kmalloc(cap + 1) : NULL; size_t ai = n; const u8 *pi = in; int ok = 0;
    while (o) { size_t ao = cap - len; u8 *po = o + len; BrotliDecoderResult r = BrotliDecoderDecompressStream(s, &ai, &pi, &ao, &po, NULL); len = (u32)(po - o); if (r == BROTLI_DECODER_RESULT_SUCCESS) { ok = 1; break; } if (r != BROTLI_DECODER_RESULT_NEEDS_MORE_OUTPUT || cap >= max) break; u32 c = MIN(cap * 2, max); u8 *q = krealloc(o, c + 1); if (!q) break; o = q; cap = c; }
    if (s) BrotliDecoderDestroyInstance(s); if (!ok) { kfree(o); return -1; } o[len] = 0; *out = o; return (int)len;
}
