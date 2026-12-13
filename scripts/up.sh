#!/usr/bin/env bash
# Create (or start) the lab VMs, then provision them. Safe to re-run.
source "$(dirname "$0")/lib.sh"

mkdir -p "$ROOT/.keys" "$ROOT/.build"
KEY="$ROOT/.keys/cluster_ed25519"
[[ -f "$KEY" ]] || ssh-keygen -q -t ed25519 -N '' -C foamlab -f "$KEY"

sed "s|__PUBKEY__|$(cat "$KEY.pub")|" "$ROOT/vm/cloud-init.yaml.tmpl" > "$ROOT/.build/cloud-init.yaml"
CLOUD_INIT="$(host_path "$ROOT/.build/cloud-init.yaml")"

existing="$("$MP" list --format csv | tr -d '\r' | tail -n +2 | cut -d, -f1)"

for n in $(nodes); do
  if grep -qx "$n" <<<"$existing"; then
    echo "[vm] $n exists — starting"
    "$MP" start "$n" >/dev/null 2>&1 || true
    continue
  fi
  if [[ "$n" == "$HEAD_NAME" ]]; then
    cpus=$HEAD_CPUS mem=$HEAD_MEM disk=$HEAD_DISK
  else
    cpus=$NODE_CPUS mem=$NODE_MEM disk=$NODE_DISK
  fi
  echo "[vm] launching $n ($cpus vCPU, $mem RAM, $disk disk)"
  "$MP" launch "$UBUNTU_IMAGE" --name "$n" --cpus "$cpus" --memory "$mem" \
    --disk "$disk" --cloud-init "$CLOUD_INIT"
done

"$(dirname "$0")/provision.sh" "$@"
