#!/usr/bin/env bash
# Stop the lab VMs.  With --purge, delete them entirely.
source "$(dirname "$0")/lib.sh"

# shellcheck disable=SC2046
if [[ "${1:-}" == "--purge" ]]; then
  "$MP" delete $(nodes) && "$MP" purge
  echo "[vm] deleted"
else
  "$MP" stop $(nodes)
  echo "[vm] stopped (run 'make up' to start again)"
fi
