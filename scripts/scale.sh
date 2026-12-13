#!/usr/bin/env bash
# Run the strong-scaling sweep on the cluster. Arguments go to scaling-sweep.sh:
#   make scale                                   # pitzDaily at 1 2 4 ranks
#   make scale ARGS='--ranks "1 2 4" --iters 500'
source "$(dirname "$0")/lib.sh"

args=""
for a in "$@"; do args+=" $(printf '%q' "$a")"; done
head_exec sudo -u cfd -H bash -lc "~/jobs/scaling-sweep.sh$args"
