# foamlab — a home HPC cluster for OpenFOAM

Infrastructure-as-code for a small Slurm + MPI cluster dedicated to OpenFOAM.

- **Phase 1 (this repo today):** a 3-VM cluster on a laptop, built with Multipass and Ansible.
- **Phase 2:** the same playbooks pointed at real servers on InfiniBand.

```
              ┌────────────── laptop (Windows + WSL2) ──────────────┐
              │  make up / make provision / make test               │
              └──────────────────────────┬──────────────────────────┘
                                         │ multipass
        ┌────────────────────────────────┼────────────────────────────────┐
        │  head                          │                                 │
        │  • Ansible control node        ▼                                 │
        │  • NFS server  (/shared)   node01                node02          │
        │  • slurmctld, slurmdbd     • slurmd              • slurmd        │
        │  • munge                   • munge               • munge         │
        │                            • NFS client          • NFS client    │
        │          OpenFOAM + Open MPI installed identically on all nodes  │
        └──────────────────────────────────────────────────────────────────┘
```

## What gets built

| Layer | Role | Notes |
|---|---|---|
| Base OS, `/etc/hosts`, chrony, fixed UIDs | `common` | munge/slurm get the same UID everywhere |
| Shared filesystem | `nfs_server`, `nfs_client` | `/shared/home`, `/shared/apps` exported from `head` |
| Cluster user `cfd` | `cluster_user` | Home on NFS, so passwordless SSH works for MPI |
| Authentication | `munge` | One key, distributed from `head` |
| Scheduler | `slurm` | `slurm.conf` generated from Ansible facts; cgroup v2 core pinning and memory limits |
| Job accounting | `slurmdbd` | `slurmdbd` + MariaDB on `head`; `sacct` / `sreport` for per-job history |
| Solver | `openfoam` | ESI (openfoam.com) or Foundation (openfoam.org), see `group_vars/all.yml` |

## Prerequisites (Windows)

Pick the route that fits your Windows edition:

- **Windows Home (tested):** run Multipass *inside* WSL2. WSL2 on Windows 11 exposes `/dev/kvm`, so the VMs run nested and share a bridge, which lets them reach each other.
  Requires `systemd=true` in `/etc/wsl.conf`. Then run `sudo snap install multipass`. The first start can take a minute while the daemon creates its certificates.
  The VMs count against the WSL memory limit (`memory=` in `%UserProfile%\.wslconfig`).
- **Windows Pro/Education:** Multipass for Windows from <https://multipass.run> with the **Hyper-V** backend. The scripts call `multipass.exe` from WSL automatically when no Linux `multipass` is installed.
  Don't use the VirtualBox backend: its VMs can't reach each other without bridged networking.

Both routes also need:

- **WSL2 Ubuntu** with `make`, `python3`, `openssh-client`.
- About 9 GB free RAM for the default sizes. Edit `config.env` to shrink or grow the VMs.

## Quick start

```bash
git clone git@github.com:tjjones6/foamlab.git && cd foamlab
make up       # create VMs + run the full playbook (first run ~15–25 min)
make test     # pitzDaily, 4 MPI ranks across 2 nodes, via Slurm, then sacct
make shell    # log in as cfd on the head node
```

Day to day:

```bash
make provision                    # re-apply everything (idempotent)
make provision ARGS="--tags slurm"  # just one layer
make down                         # stop VMs;  make destroy  deletes them
```

**After a Windows or WSL restart**, the VMs may get new IP addresses. Run `make up`.
It starts the VMs, regenerates the inventory, and fixes `/etc/hosts`, the NFS exports, and the mounts.

## Repo layout

```
config.env                 VM sizes
vm/cloud-init.yaml.tmpl    first-boot config (injects cluster SSH key)
scripts/                   multipass wrappers (up, provision, test, shell, down)
ansible/site.yml           the whole cluster, top to bottom
ansible/roles/             one role per layer
ansible/inventory/         vms.ini is generated; hardware.ini.example is for Phase 2
jobs/                      Slurm job scripts copied to ~cfd/jobs
```

Generated keys and inventory live in `.keys/`, `.build/` and `vms.ini`. All of them are git-ignored.

## Running your own case

```bash
make shell
cp -r /path/to/case ~/cases/myCase && cd ~/cases/myCase
# write system/decomposeParDict with numberOfSubdomains = total ranks
sbatch --nodes=2 --ntasks-per-node=2 ~/jobs/pitzDaily-mpi.sbatch   # or your own script
squeue; sinfo
sacct -X --format=JobID,JobName,State,Elapsed,NCPUS,MaxRSS   # job history
```

## Scaling sweeps

`make scale` runs one case at several rank counts and reports speedup and parallel efficiency:

```bash
make scale                                        # pitzDaily, 1 2 4 ranks, 200 iterations
make scale ARGS='--ranks "1 2 4 8 16" --iters 500'
# on the head node, your own case:
~/jobs/scaling-sweep.sh --case ~/cases/myCase --solver simpleFoam --ranks "8 16 32 64"
```

- Each run is queued alone, on whole nodes, so runs never share CPUs or network.
- Only the solver is timed (OpenFOAM's `ClockTime`); meshing and `decomposePar` are not.
- Steady cases run a fixed `--iters` count with `residualControl` removed, so every run does the same work. Use `--iters 0` to run the case's `controlDict` unchanged (e.g. transient cases).
- Results go to `~/scaling/<timestamp>/results.csv`, with per-run logs in `run-<ranks>/`.

On the laptop VMs all ranks share one CPU, so the numbers only check the tooling. Meaningful scaling data needs Phase 2 hardware.

## Roadmap

- [x] Phase 1: VM cluster — NFS, munge, Slurm, Open MPI, OpenFOAM
- [x] Slurm accounting (`slurmdbd` + MariaDB) and cgroup enforcement
- [ ] Monitoring: Prometheus node_exporter + Grafana
- [ ] Phase 2: 3× dual-socket servers. New `infiniband` role: `rdma-core`, `opensm` on head, IPoIB, UCX for Open MPI
- [ ] Scaling study: OpenFOAM strong scaling across cores and nodes, TCP vs InfiniBand
