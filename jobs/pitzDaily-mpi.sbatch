#!/bin/bash
#SBATCH --job-name=pitzDaily
#SBATCH --nodes=2
#SBATCH --ntasks-per-node=2
#SBATCH --time=00:30:00
#SBATCH --output=%x-%j.out

# Smoke test: split the pitzDaily tutorial across every allocated core and run
# it with MPI. If this passes, NFS + Slurm + munge + MPI + OpenFOAM all work.

source /shared/apps/foam-env.sh   # before set -e: OpenFOAM's bashrc isn't strict-safe
set -eo pipefail

echo "== Allocation: $SLURM_JOB_NUM_NODES nodes, $SLURM_NTASKS MPI ranks"
srun hostname | sort | uniq -c

CASE="$HOME/cases/pitzDaily-$SLURM_JOB_ID"
mkdir -p "$HOME/cases"
if [ -d "$FOAM_TUTORIALS/incompressible/simpleFoam/pitzDaily" ]; then
  cp -r "$FOAM_TUTORIALS/incompressible/simpleFoam/pitzDaily" "$CASE"   # ESI
  SOLVER=(simpleFoam)
else
  cp -r "$FOAM_TUTORIALS/incompressibleFluid/pitzDaily" "$CASE"         # Foundation
  SOLVER=(foamRun -solver incompressibleFluid)
fi
cd "$CASE"

cat > system/decomposeParDict <<EOF
FoamFile { version 2.0; format ascii; class dictionary; object decomposeParDict; }
numberOfSubdomains $SLURM_NTASKS;
method scotch;
EOF

blockMesh      > log.blockMesh
decomposePar   > log.decomposePar
mpirun -np "$SLURM_NTASKS" "${SOLVER[@]}" -parallel > log.solver
reconstructPar -latestTime > log.reconstructPar

echo "== Finished. Case: $CASE"
grep -E '^Time = ' log.solver | tail -1
grep 'ExecutionTime' log.solver | tail -1
