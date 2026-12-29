#pragma once
#include <time.h>
struct timeval { long long tv_sec; long tv_usec; };
int gettimeofday(struct timeval *, void *);
