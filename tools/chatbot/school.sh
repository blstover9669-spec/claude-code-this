#!/bin/bash
# train.py, keeping its memory between the lessons (a third faster):  school.sh the same as for train.py
export MALLOC_MMAP_THRESHOLD_=4000000000 MALLOC_TRIM_THRESHOLD_=8000000000 MALLOC_TOP_PAD_=300000000
exec python "$(dirname "$0")/train.py" "$@"
