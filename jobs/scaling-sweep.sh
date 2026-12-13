#!/bin/bash
# Strong-scaling sweep: run one case at several rank counts and tabulate
# wall time, speedup and parallel efficiency.
#
#   ~/jobs/scaling-sweep.sh [options]
#     --case DIR           case to run (default: the pitzDaily tutorial)
#     --solver "CMD"       solver command (default: picked for pitzDaily)
#     --ranks "1 2 4"      rank counts to run (default: 1 2 4)
#     --per-node N         ranks per node (default: cores per compute node)
#     --iters N            fixed iteration count for steady cases (default: 200;
#                          0 runs the case's own controlDict unchanged)
#
# Runs are queued one at a time (--dependency=singleton) on exclusive nodes,
# so they never share CPUs or network. Results: ~/scaling/<timestamp>/results.csv
set -euo pipefail

CASE="" SOLVER="" RANKS="1 2 4" PER_NODE="" ITERS=200
while [ $# -gt 0 ]; do
  case "$1" in
    --case) CASE="$2"; shift 2 ;;
    --solver) SOLVER="$2"; shift 2 ;;
    --ranks) RANKS="$2"; shift 2 ;;
    --per-node) PER_NODE="$2"; shift 2 ;;
    --iters) ITERS="$2"; shift 2 ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

set +eu; source /shared/apps/foam-env.sh; set -eu
RANKS=$(tr ' ' '\n' <<< "$RANKS" | grep -E '^[0-9]+$' | sort -n | uniq | tr '\n' ' ')

if [ -z "$CASE" ]; then
  if [ -d "$FOAM_TUTORIALS/incompressible/simpleFoam/pitzDaily" ]; then
    CASE="$FOAM_TUTORIALS/incompressible/simpleFoam/pitzDaily"; SOLVER="${SOLVER:-simpleFoam}"
  else
    CASE="$FOAM_TUTORIALS/incompressibleFluid/pitzDaily"
    SOLVER="${SOLVER:-foamRun -solver incompressibleFluid}"
  fi
fi
[ -d "$CASE/system" ] || { echo "not an OpenFOAM case: $CASE" >&2; exit 2; }
[ -n "$SOLVER" ] || { echo "--solver is required with --case" >&2; exit 2; }
CASE="$(cd "$CASE" && pwd)"

if [ -z "$PER_NODE" ]; then
  PER_NODE=$(sinfo -h -p compute -o '%c' | sort -n | head -1)
fi
max_nodes=$(sinfo -h -p compute -o '%D' | head -1)

OUT="$HOME/scaling/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
[ "$ITERS" = 0 ] && ITERS=""

echo "== Case:   $CASE"
echo "== Solver: $SOLVER   iterations: ${ITERS:-as in controlDict}"
echo "== Ranks:  $RANKS   ($PER_NODE per node)"
echo "== Output: $OUT"

jobs=()
for r in $RANKS; do
  nodes=$(( (r + PER_NODE - 1) / PER_NODE ))
  if [ "$nodes" -gt "$max_nodes" ]; then
    echo "skip $r ranks: needs $nodes nodes, partition has $max_nodes" >&2
    continue
  fi
  id=$(cd "$OUT" && SCALE_CASE="$CASE" SCALE_SOLVER="$SOLVER" SCALE_ITERS="$ITERS" SCALE_OUT="$OUT" \
       sbatch --parsable --export=ALL --dependency=singleton --job-name=scaling \
              --nodes="$nodes" --ntasks="$r" "$HOME/jobs/scaling-run.sbatch")
  echo "   submitted $r ranks on $nodes node(s): job $id"
  jobs+=("$id")
done
[ ${#jobs[@]} -gt 0 ] || { echo "nothing to run" >&2; exit 1; }

# Wait for the last job in the chain; singleton runs them in submit order
echo "== Waiting for ${#jobs[@]} runs (squeue -n scaling to watch)..."
while squeue -h -j "$(IFS=,; echo "${jobs[*]}")" 2>/dev/null | grep -q .; do sleep 10; done

{
  echo "ranks,nodes,nodelist,jobid,cells,steps,execution_s,clock_s"
  for r in $RANKS; do
    f="$OUT/run-$r/result.csv"
    [ -f "$f" ] && cat "$f"
  done
} > "$OUT/raw.csv"

# Speedup and efficiency against the smallest rank count that finished
awk -F, 'NR==1 {next}
  { n++; r[n]=$1; nd[n]=$2; cells[n]=$5; steps[n]=$6; t[n]=$8; line[n]=$0 }
  END {
    if (n == 0) { print "no runs finished; see the *.out files" > "/dev/stderr"; exit 1 }
    print "ranks,nodes,cells,steps,clock_s,speedup,efficiency,cells_per_rank" > OUT "/results.csv"
    printf "\n%6s %6s %10s %7s %10s %8s %10s %14s\n", "ranks","nodes","cells","steps","clock_s","speedup","efficiency","cells/rank"
    for (i = 1; i <= n; i++) {
      s = (t[i] > 0) ? (t[1] / t[i]) : 0
      e = s * r[1] / r[i]
      cpr = (cells[i] > 0) ? int(cells[i] / r[i]) : ""
      printf "%6d %6d %10s %7d %10.1f %8.2f %9.0f%% %14s\n", r[i], nd[i], cells[i], steps[i], t[i], s, 100*e, cpr
      printf "%d,%d,%s,%d,%s,%.3f,%.3f,%s\n", r[i], nd[i], cells[i], steps[i], t[i], s, e, cpr >> OUT "/results.csv"
    }
  }' OUT="$OUT" "$OUT/raw.csv"

failed=$(sacct -n -X -P -j "$(IFS=,; echo "${jobs[*]}")" -o JobID,State | grep -v COMPLETED || true)
[ -z "$failed" ] || { echo; echo "== Some runs did not complete:"; echo "$failed"; }

echo
echo "== Results: $OUT/results.csv  (raw: raw.csv, per-run logs: run-*/log.*)"
