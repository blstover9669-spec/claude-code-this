/* Hardware an Android app may ask for. The motion sensor is real input: the arrow keys tilt the phone.
 * There is no camera, and apps are told so. */
#include "nat.h"
#include "../drv/drv.h"
typedef struct sq { struct sq *next; jvm *vm; void *mq; jobj *weak, *buf; u32 period, due; bool on; } sq_t;
static sq_t *sqs; static mutex_t sl; static float tx, ty; static u32 tilt_at;

static void tilt(void) {                                                                   /* eases towards the held direction, back to flat when released */
    u32 n = now_ms(), d = n - tilt_at; tilt_at = n; float k = d > 400 ? 1 : d / 160.0f; if (k > 1) k = 1;
    float wx = (key_down(KEY_LEFT) ? 5.0f : 0) - (key_down(KEY_RIGHT) ? 5.0f : 0), wy = (key_down(KEY_DOWN) ? 5.0f : 0) - (key_down(KEY_UP) ? 5.0f : 0); tx += (wx - tx) * k; ty += (wy - ty) * k; if (fabsf(tx) < 0.02f) tx = 0; if (fabsf(ty) < 0.02f) ty = 0;
}
bool sens_poll(jthread *t, void *mq) {
    for (sq_t *q = sqs; q; q = q->next) {
        if (!q->on || q->mq != mq || (i32)(now_ms() - q->due) < 0) continue; u32 n = now_ms(); q->due = n - q->due > 100 ? n + q->period : q->due + q->period; mutex_lock(&sl); tilt(); float v[3] = { tx, ty, sqrtf(9.80665f * 9.80665f - tx * tx - ty * ty) }; mutex_unlock(&sl);
        u32 o[2] = {0}; if (!jcallv(t, q->weak, "get", "()Ljava/lang/Object;", o) || !o[0]) { q->on = false; return false; } jarr *b = ARR(q->buf); for (int i = 0; i < 3 && i < (int)b->len; i++) b->fl[i] = v[i]; i64 ts = (i64)now_us() * 1000;
        jcallv(t, REF(o[0]), "dispatchSensorEvent", "(I[FIJ)V", NULL, 1, (u32)q->buf, 3, (u32)ts, (u32)(ts >> 32)); return true;
    } return false;
}
u32 sens_wait(void *mq, u32 w) { for (sq_t *q = sqs; q; q = q->next) if (q->on && q->mq == mq) { i32 d = (i32)(q->due - now_ms()); if (d < 1) d = 1; if ((u32)d < w) w = (u32)d; } return w; }
static void sq_del(sq_t *q) { for (sq_t **p = &sqs; *p; p = &(*p)->next) if (*p == q) { *p = q->next; break; } kfree(q); }
void dev_end(jvm *vm) { mutex_lock(&sl); for (sq_t *q = sqs, *n; q; q = n) { n = q->next; if (q->vm == vm) sq_del(q); } mutex_unlock(&sl); }

N(nop) { } N(zero) { r[0] = r[1] = 0; } N(one_j) { RJ(r, 1); }
static void put_s(jthread *t, jobj *o, const char *f, const char *s) { volatile u32 k = (u32)o; jobj *v = str_new8(t, s); set_i(REF(k), f, NULL, (u32)v); }
N(s_at) {
    if (a[3]) { r[0] = 0; return; } jobj *o = REF(a[2]); put_s(t, o, "mName", "SansasOS tilt (arrow keys)"); put_s(t, o, "mVendor", "SansasOS"); put_s(t, o, "mStringType", "android.sensor.accelerometer"); put_s(t, o, "mRequiredPermission", "");
    set_i(o, "mVersion", NULL, 1); set_i(o, "mHandle", NULL, 1); set_i(o, "mType", NULL, 1); set_i(o, "mMaxRange", NULL, FB(19.6133f)); set_i(o, "mResolution", NULL, FB(0.01f)); set_i(o, "mPower", NULL, FB(0.1f)); set_i(o, "mMinDelay", NULL, 10000); set_i(o, "mMaxDelay", NULL, 200000); r[0] = 1;
}
N(s_new) { sq_t *q = kzalloc(sizeof *q); q->vm = t->vm; q->weak = REF(a[2]); q->buf = REF(a[4]); pin(t->vm, q->weak); pin(t->vm, q->buf); jobj *m = REF(a[3]); jfield *f = field_find(m->cls, "mPtr", NULL); q->mq = f ? (void *)m->f[f->slot] : NULL; mutex_lock(&sl); q->next = sqs; sqs = q; mutex_unlock(&sl); RJ(r, (u32)q); }
N(s_free) { sq_t *q = PTR(sq_t, 0); if (!q) return; unpin(t->vm, q->weak); unpin(t->vm, q->buf); mutex_lock(&sl); sq_del(q); mutex_unlock(&sl); }
N(s_on) { sq_t *q = PTR(sq_t, 0); u32 us = a[3]; q->period = CLAMP(us / 1000, 10u, 200u); q->due = now_ms() + q->period; q->on = true; r[0] = 0; } N(s_off) { PTR(sq_t, 0)->on = false; r[0] = 0; }
N(c_none) { r[0] = (u32)-19; }                                                             /* no such device */
#define SM "android/hardware/SystemSensorManager"
#define SQ "android/hardware/SystemSensorManager$BaseEventQueue"
static const natdef_j T[] = {
    { SM, "nativeClassInit", nop }, { SM, "nativeCreate", one_j }, { SM, "nativeGetSensorAtIndex", s_at }, { SM, "nativeIsDataInjectionEnabled", zero }, { SQ, "nativeInitBaseEventQueue", s_new }, { SQ, "nativeEnableSensor", s_on }, { SQ, "nativeDisableSensor", s_off }, { SQ, "nativeDestroySensorEventQueue", s_free }, { SQ, "nativeFlushSensor", zero }, { SQ, "nativeInjectSensorData", c_none },
    { "android/hardware/Camera", "getNumberOfCameras", zero }, { "android/hardware/Camera", "native_setup", c_none }, { "android/hardware/Camera", "native_release", nop },
};
void nat_dev_init(void) { nat_register(T, ARRAY_LEN(T)); }
