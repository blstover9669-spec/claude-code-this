#pragma once
typedef long long time_t;
struct tm { int tm_sec, tm_min, tm_hour, tm_mday, tm_mon, tm_year, tm_wday, tm_yday, tm_isdst;
    long tm_gmtoff;
};
struct tm *localtime(const time_t *);
static inline struct tm *localtime_r(const time_t *t, struct tm *o) { (void)t; *o = (struct tm){0}; return o; }                 /* the phone's clock is local time already: no zone offset */
struct timespec { time_t tv_sec; long tv_nsec; };
#define CLOCK_REALTIME 0
#define CLOCK_MONOTONIC 1
int clock_gettime(int, struct timespec *);
