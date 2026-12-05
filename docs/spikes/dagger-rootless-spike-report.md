# Spike 2 report: Dagger rootless-sandbox acceptance test

Status: Passed on 2026-12-05 (Task `B0.5-10`, `REQ-18-011`, `REQ-23-060`,
`REQ-33-001`)
Related: [part 18](../spec/18-open-questions.md),
[part 23](../spec/23-aegis-and-quality-loop.md),
[part 33](../spec/33-build-order-and-maintenance.md),
[B0.5 plan](../build-plan/B0.5-pipeline-and-host.md),
[ADR-0033](../adr/0033-dagger-pipeline.md)

## Objective

Verify on the Dell host that Dagger (`v0.21.12`) executes containerized
workloads inside a genuine rootless container engine with zero host Docker
socket access, strict `user-<ci-uid>.slice` cgroup v2 memory enforcement under
`meanders-ci-slice-guard.sh`, and zero caches or container state written to the
OS SSD.

## Execution command

```bash
bash tools/spikes/tests/test-dagger-rootless-spike.sh
bash tools/spikes/tests/mutate-dagger-rootless-spike.sh
bash tools/spikes/dagger-rootless-spike.sh --format json
bash tools/host/verify-host.sh
```

## Measured live results

| Check | Measured result | Status |
|---|---|---|
| Dagger CLI | `dagger v0.21.12 (image://registry.dagger.io/engine:v0.21.12) linux/amd64` | PASS |
| Unprivileged CI user | `meanders-ci` (`uid=1001`, sole group `meanders-ci`; not in `docker` or `sudo`; subuid/subgid `165536:65536`) | PASS |
| CI home and storage root | `/srv/data/meanders/rootless-ci/` (`home`, `docker-data`, `cache`, `config`, `data`, `run`, `tmp`) | PASS |
| Rootful socket denial | `meanders-ci` connecting to `unix:///var/run/docker.sock` fails with `permission denied` (`EACCES`); rootful `docker ps -a` stays empty | PASS |
| Rootless Docker engine | `dockerd-rootless.sh` systemd user unit (`overlayfs`, `CgroupDriver=systemd`, `CgroupVersion=2`, `SecurityOptions=[seccomp, rootless, cgroupns]`) | PASS |
| Cgroup v2 slice guard | `meanders-ci-slice-guard.sh` capped `user-1001.slice` at `1610612736` bytes (`MemorySwapMax=0`) while shrinking `meanders.slice` to `12348030976` bytes, then restored `idle` (`13958643712` bytes) | PASS |
| Container execution | `dagger --progress=plain query` ran `alpine:3.21` and returned `DAGGER_ROOTLESS_OK uid=0 arch=x86_64` | PASS |
| Engine kernel isolation | `dagger-engine-v0.21.12` host UID `1001:1001:1001:1001` (Real/Effective/Saved/FS all `meanders-ci`), full `/proc/<pid>/uid_map` scan confirms `0:1001:1` and no line maps host root, single-line unified cgroup v2 under `0::/user.slice/user-1001.slice/...` | PASS |
| Engine volume storage | `/var/lib/dagger` mounted from `/srv/data/meanders/rootless-ci/docker-data/volumes/<id>/_data` (`1.1G` on data SSD) | PASS |
| OS SSD isolation | `os_ssd_clean=true` (before/after `find -H` snapshot of `~/.cache/dagger`, `~/.config/dagger`, `~/.local/share/docker`, `/home/meanders-ci`, and `uid=1001` entries in `/tmp` covering both `dagger version` and live execution) | PASS |
| Live execution time | `1537–2514 ms` (warm rootless engine across repeated guarded live runs, including `SPIKE_ENV_FILE=""` under `sudo env_reset`) | PASS |
| Host hardening baseline | `tools/host/verify-host.sh` passes 100 percent (`docker.service`, `meanders.slice`, `/srv/data` immutable and `noatime`, zram, sysctl) | PASS |

## Key technical findings

1. **Dedicated unprivileged CI account enforces kernel-level socket denial:**
   Running `dockerd-rootless.sh` under `meanders-ci` (UID `1001`, sole group
   `meanders-ci`, home on `/srv/data/meanders/rootless-ci/home`) physically
   blocks access to rootful `/var/run/docker.sock` (`srw-rw---- root:docker`)
   while leaving rootful `docker.service` untouched.
2. **Systemd user cgroup v2 delegation works cleanly with `meanders-ci-slice-guard.sh`:**
   Because `B0.5-04` delegates `memory cpu pids` on `user@.service`, the
   rootless `docker.service` user unit and every `dagger-engine` container
   scope sit directly inside `user-1001.slice` with `MemorySwapMax=0` and total
   host memory bounded by `resources.cap_gb`.
3. **Ubuntu `sudo` `use_pty` and Dagger TTY detachment:** Non-interactive
   runners invoking `dagger` or nested `sudo` under `timeout` can receive
   `SIGTTIN`/`SIGTTOU` if a controlling terminal remains attached. Wrapping
   calls with `setsid -w timeout -k 5 <sec>`, `</dev/null`, `DO_NOT_TRACK=1`,
   and `DAGGER_NO_NAG=1` eliminates hangs and keeps runs deterministic.
4. **Native `overlayfs` and AppArmor `rootlesskit` profile:** Ubuntu ships an
   unprivileged user-namespace profile for `/usr/bin/rootlesskit`, enabling
   rootless Docker with native `overlayfs` and `slirp4netns --disable-host-loopback`
   with no extra host kernel relaxations.

## Automated verification summary

* Script: `tools/spikes/dagger-rootless-spike.sh` (`shellcheck` clean, zero Python)
* Unit and edge-case suite: `tools/spikes/tests/test-dagger-rootless-spike.sh`
  (`73/73` PASS)
* Shell mutation suite: `tools/spikes/tests/mutate-dagger-rootless-spike.sh`
  (`50/50` killed, `100%`, meeting `>= 90%` per ADR-0098)
