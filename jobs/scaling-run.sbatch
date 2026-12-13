#!/bin/bash
#SBATCH --job-name=scaling
#SBATCH --exclusive
#SBATCH --time=04:00:00
#SBATCH --output=%x-%j.out

# One point of a strong-scaling sweep: the same case on $SLURM_NTASKS ranks.
# Submitted by scaling-sweep.sh, which sets --nodes/--ntasks and exports:
#   SCALE_CASE    case directory to copy (must not be modified)
#   SCALE_SOLVER  solver command, e.g. "simpleFoam" or "foamRun -solver incompressibleFluid"
#   SCALE_ITERS   fixed number of iterations (steady cases), or empty to run as-is
#   SCALE_OUT     sweep directory; this run writes into $SCALE_OUT/run-<ranks>
#
# Only the solver is timed. Meshing and decomposition happen first, untimed.

source /shared/apps/foam-env.sh   # before set -e: OpenFOAM's bashrc isn't strict-safe
set -euo pipefail

RUN="$SCALE_OUT/run-$SLURM_NTASKS"
rm -rf "$RUN"
cp -r "$SCALE_CASE" "$RUN"
cd "$RUN"
read -r -a SOLVER <<< "$SCALE_SOLVER"

echo "== $SLURM_NTASKS ranks on $SLURM_JOB_NUM_NODES node(s): $SLURM_JOB_NODELIST"

if [ ! -f constant/polyMesh/owner ] && [ ! -f constant/polyMesh/owner.gz ]; then
  blockMesh > log.blockMesh
fi

# Fixed work per run: same iteration count, no convergence stop, one write at the end.
if [ -n "${SCALE_ITERS:-}" ]; then
  foamDictionary system/controlDict -entry startFrom -set latestTime > /dev/null
  start=$(foamListTimes -latestTime -withZero 2>/dev/null | tail -1)
  end=$(( ${start:-0} + SCALE_ITERS ))
  foamDictionary system/controlDict -entry endTime -set "$end" > /dev/null
  foamDictionary system/controlDict -entry writeControl -set timeStep > /dev/null
  foamDictionary system/controlDict -entry writeInterval -set "$SCALE_ITERS" > /dev/null
  for algo in SIMPLE PIMPLE; do
    foamDictionary system/fvSolution -entry "$algo/residualControl" -remove > /dev/null 2>&1 || true
  done
fi

if [ "$SLURM_NTASKS" -eq 1 ]; then
  "${SOLVER[@]}" > log.solver 2>&1
else
  cat > system/decomposeParDict <<EOF
FoamFile { version 2.0; format ascii; class dictionary; object decomposeParDict; }
numberOfSubdomains $SLURM_NTASKS;
method scotch;
EOF
  decomposePar -force > log.decomposePar
  mpirun -np "$SLURM_NTASKS" --bind-to core --map-by core \
    "${SOLVER[@]}" -parallel > log.solver 2>&1
fi

# OpenFOAM's own timing: wall clock from solver start to end (no queue wait, no meshing)
last=$(grep -E '^ExecutionTime' log.solver | tail -1)
exec_s=$(awk '{print $3}' <<< "$last")
clock_s=$(awk '{print $7}' <<< "$last")
steps=$(grep -cE '^Time = ' log.solver)
# Cell count from the mesh header (cheap, unlike checkMesh on a big mesh)
cells=$(zcat -f constant/polyMesh/owner* 2>/dev/null | head -30 | grep -oE 'nCells: *[0-9]+' | grep -oE '[0-9]+' || true)

echo "$SLURM_NTASKS,$SLURM_JOB_NUM_NODES,$SLURM_JOB_NODELIST,$SLURM_JOB_ID,${cells:-},$steps,$exec_s,$clock_s" \
  > "$RUN/result.csv"
echo "== Done: $steps steps, ClockTime ${clock_s}s"

# Keep the logs and result, drop the bulky fields and processor dirs
rm -rf processor* [1-9]* 2>/dev/null || true
