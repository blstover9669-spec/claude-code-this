#!/bin/bash
# train.py with a better way to keep its memory between the lessons (a third
# faster; needs libjemalloc2):  school.sh the same as for train.py
export LD_PRELOAD=/usr/lib/x86_64-linux-gnu/libjemalloc.so.2 MALLOC_CONF="background_thread:true,dirty_decay_ms:20000,muzzy_decay_ms:20000,narenas:4"
exec python "$(dirname "$0")/train.py" "$@"
