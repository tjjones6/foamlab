#!/usr/bin/env bash
# Refresh inventory, push the repo to the head node, and run the playbook there.
# Extra args go to ansible-playbook, e.g.:  ./scripts/provision.sh --tags slurm
source "$(dirname "$0")/lib.sh"

write_inventory
sync_to_head

head_exec bash -c 'command -v ansible-playbook >/dev/null ||
  (sudo apt-get update -q && sudo DEBIAN_FRONTEND=noninteractive apt-get install -yq ansible)'

head_exec bash -c "cd ~/foamlab/ansible && ansible-playbook site.yml $*"
