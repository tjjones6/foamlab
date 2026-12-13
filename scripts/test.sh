#!/usr/bin/env bash
# Submit the MPI smoke test through Slurm and print the result.
source "$(dirname "$0")/lib.sh"

head_exec sudo -u cfd -H bash -lc '
  sinfo
  cd ~/jobs
  sbatch --wait pitzDaily-mpi.sbatch
  tail -n 25 "$(ls -t pitzDaily-*.out | head -1)"
'
