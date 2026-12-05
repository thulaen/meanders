# Spike 3 report: `resources.cap_gb` cgroup v2 ceiling enforcement

Status: Passed on 2026-12-05 (Task `B0.5-11`, `REQ-33-001`, `REQ-34-001`,
`REQ-34-021`)
Related: [part 33](../spec/33-build-order-and-maintenance.md),
[part 34](../spec/34-operating-profile-and-resource-budget.md),
[B0.5 plan](../build-plan/B0.5-pipeline-and-host.md),
[ADR-0034](../adr/0034-dell-cap-observability-and-backup-host-role.md),
[ADR-0076](../adr/0076-single-balanced-profile-and-budget-decisions.md),
[ADR-0097](../adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md)

## Objective

Verify on the Dell host that the unified cgroup v2 hierarchy enforces
`resources.cap_gb` (`13.0 GiB` = `13958643712` bytes) across `meanders.slice`
and `user-<ci-uid>.slice` in both `day` and `test-stage` modes (checked against
both systemd unit properties and kernel cgroupfs `memory.max`,
`memory.swap.max`, and `memory.swap.current`), keeps swap strictly disabled for
`meanders.slice` (`MemorySwapMax=0`) with zero active disk swap, and contains a
synthetic child-cgroup memory overrun cleanly inside the stressed transient
unit with zero collateral OOM kills and zero residual failed units.

## Execution command

```bash
bash tools/spikes/tests/test-cgroup-cap-spike.sh
bash tools/spikes/tests/mutate-cgroup-cap-spike.sh
bash tools/spikes/cgroup-cap-spike.sh --format json
bash tools/spikes/cgroup-cap-spike.sh --format text
bash tools/host/verify-host.sh
```

## Measured live results

| Check | Measured result | Status |
|---|---|---|
| Cgroup v2 filesystem | `/sys/fs/cgroup` mounted as unified `cgroup2fs` | PASS |
| Parent slice idle cap | `meanders.slice` `MemoryMax=13958643712` (`13.0 GiB`) matching kernel `memory.max=13958643712`; `MemorySwapMax=0`, `memory.swap.max=0`, `memory.swap.current=0`, `memory.swap.peak=0` | PASS |
| Host swap posture | `/proc/swaps` reports zero disk swap devices (`zram_devs=1`, host-only `/dev/zram0` permitted by part 34) | PASS |
| Live combined memory | `meanders.slice` + `user-1001.slice` combined `memory.current=582426624` to `595800064` bytes (`<= 13958643712`) | PASS |
| Guarded `day` mode | `meanders-ci-slice-guard.sh` set `meanders.slice=12348030976`, `user-1001.slice=1610612736` (`MemorySwapMax=0`), matching kernel cgroupfs `memory.max`, `memory.swap.max=0`, and `memory.swap.current=0` on both slices; sum `13958643712` (`<= cap`), live combined `579280896`, restored `OK   idle` | PASS |
| Guarded `test-stage` mode | `meanders-ci-slice-guard.sh` set `meanders.slice=11381665792`, `user-1001.slice=2576977920` (`MemorySwapMax=0`), matching kernel cgroupfs `memory.max`, `memory.swap.max=0`, and `memory.swap.current=0` on both slices; sum `13958643712` (`<= cap`), live combined `572198912`, restored `OK   idle` | PASS |
| Synthetic stress probe | Disposable transient unit `meanders-cgroup-cap-probe-<pid>-<epoch>.service` under `meanders.slice` with `MemoryMax=67108864` (`64 MiB`), `MemorySwapMax=0`, `OOMPolicy=kill` allocating `128 MiB` resident buffers in Node 24 LTS hit `Result=oom-kill` (`ExecMainStatus=9`, `MemoryPeak=67108864`, `MemorySwapPeak=0`, `oom_kill` delta `+2`) | PASS |
| Zero swap activity | Post-probe `meanders.slice` `memory.swap.current=0`, `memory.swap.peak=0`, probe `MemorySwapPeak=0`, zero active disk swap devices | PASS |
| Kernel OOM containment | Kernel journal (`journalctl -k --after-cursor`) recorded `oom-kill:constraint=CONSTRAINT_MEMCG` strictly scoped to `oom_memcg=/meanders.slice/<probe-unit>,task_memcg=/meanders.slice/<probe-unit>` with zero foreign cgroup OOM kills and zero global host OOM kills | PASS |
| Live service survival | `docker.service`, `meanders-receiptd.service`, and `meanders-egress-proxy.service` remained `active` with identical `MainPID` before and after the stress probe | PASS |
| Clean transient teardown | Any non-`oom-kill` transient unit is stopped before `systemctl reset-failed <probe-unit>` removes it; zero `meanders-cgroup-cap-probe-*` units left in `systemctl --failed` | PASS |
| Live execution time | `730 to 1424 ms` across repeated live runs (`130 ms` in `--dry-run`) | PASS |
| Host hardening baseline | `tools/host/verify-host.sh` passes 100 percent (`docker.service`, `meanders.slice`, `/srv/data` immutable and `noatime`, zram, sysctl) | PASS |

## Key technical findings

1. **Dual-mode top-level slice coordination hits `resources.cap_gb` in kernel cgroupfs:**
   Under both `day` (`12348030976 + 1610612736`) and `test-stage`
   (`11381665792 + 2576977920`), `meanders-ci-slice-guard.sh` dynamically
   shrinks `meanders.slice` and caps `user-1001.slice` with `MemorySwapMax=0`,
   verified directly in both systemd properties and kernel cgroupfs
   (`memory.max`, `memory.swap.max=0`, `memory.swap.current=0`) so the combined
   budget never exceeds `13958643712` bytes (`13.0 GiB`), then restores idle.
2. **Kernel cgroup v2 enforces hard OOM isolation with zero swap:**
   With `MemoryMax=67108864`, `MemorySwapMax=0`, and `OOMPolicy=kill`, the
   Linux kernel terminates the overrunning Node 24 transient unit inside
   `meanders.slice` at exactly `67108864` bytes with `0` bytes swapped and
   zero impact on sibling host services.
3. **Cursor-anchored kernel journal checks prevent false negatives:**
   Capturing `journalctl -k -n 1 --show-cursor` immediately before launching
   the stress unit and scanning `--after-cursor` afterward (with a bounded
   retry for `journald` flush) guarantees every `oom-kill:` event produced
   during the run is verified against exact `oom_memcg` and `task_memcg`
   boundaries without 1-second timestamp overlap.
4. **Stop-then-reset teardown avoids systemd state pollution:**
   Reading `Result`, `ExecMainStatus`, `MemoryPeak`, and `MemorySwapPeak`
   immediately after `systemd-run --wait` exits, explicitly stopping any
   non-`oom-kill` unit before `systemctl reset-failed` (backed by an
   `EXIT`/`INT`/`TERM` trap), proves OOM enforcement while keeping zero active
   or failed Meanders probe units on the Dell host.

## Automated verification summary

* Script: `tools/spikes/cgroup-cap-spike.sh` (`shellcheck` clean, zero Python)
* Unit and edge-case suite: `tools/spikes/tests/test-cgroup-cap-spike.sh`
  (`95/95` PASS)
* Shell mutation suite: `tools/spikes/tests/mutate-cgroup-cap-spike.sh`
  (`60/60` killed, `100%`, meeting `>= 90%` per ADR-0098)
