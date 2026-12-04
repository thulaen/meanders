# Operating profile and resource budget

Status: Approved by the owner on 2026-12-04 (ADR-0076, ADR-0078, ADR-0079, ADR-0087, ADR-0092, ADR-0093, ADR-0096, ADR-0097)
Part: 34 of the Meanders specification
Related: [part 4](04-infrastructure.md), [part 14](14-reliability-and-operations.md),
[part 22](22-operations-and-reliability.md), [part 23](23-aegis-and-quality-loop.md),
[ADR-0034](../adr/0034-dell-cap-observability-and-backup-host-role.md),
[ADR-0044](../adr/0044-reliability-engineering-upgrade.md),
[ADR-0055](../adr/0055-adaptive-degradation-ladder.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0076](../adr/0076-single-balanced-profile-and-budget-decisions.md),
[ADR-0078](../adr/0078-balanced-profile-states-and-l12-9-model.md),
[ADR-0079](../adr/0079-staged-weekend-suites-on-the-dell.md),
[ADR-0080](../adr/0080-weekend-run-window-on-demand-stages-and-priority.md),
[ADR-0087](../adr/0087-heavy-worker-modes-and-budget-alignment.md),
[ADR-0092](../adr/0092-stanford-corenlp-and-two-speed-chunking.md),
[ADR-0093](../adr/0093-grafana-lgtm-observability-and-agent-diagnostic-mcp.md),
[ADR-0096](../adr/0096-136-hardening-and-real-world-gaps-in-release-1.md)

## Purpose

This part owns every memory limit, every internal memory setting and the proof
that the stack cannot run out of memory on the Dell. Other parts cite it and do
not restate its values (ADR-0074). The limits here are initial values. The
walking skeleton measures real use, and a measured value that does not fit
changes this part and its proof, never a limit alone.

## Parameters

| Setting | Default | Meaning |
|---|---|---|
| `resources.cap_gb` | 13.0 | Parent cgroup memory limit (ADR-0034) |
| `resources.proof_headroom_gb` | 0.25 | Static headroom in the proof |
| `resources.day_job_ceiling_gb` | 1.5 | Largest extra container job in the day state |
| `resources.heavy_job_ceiling_gb` | 3.0 | Largest worker job in the heavy window (see the proof) |
| `resources.test_stage_ceiling_gb` | 2.4 | Largest weekend test stage, all containers and JVMs together (ADR-0079) |
| `scheduler.admission_headroom_pct` | 10 | Runtime guard on measured use (part 4, scheduler) |
| `resources.agent_active_pause_extra_jobs` | true | Pause optional extra-container day jobs on 16 GB hosts (`resources.cap_gb < 20.0`) while a local coding agent is active (Gap 139 / #43) |

One resource profile exists: `balanced` (ADR-0076). It has two states, day and
heavy window (ADR-0078). The degradation ladder of ADR-0055 runs in both.

## Day state

All 16 always-on services run (ADR-0093 adds dedicated `loki` and `tempo` funded
by trimming `postgres` and `opensearch` with zero net change to `L`). Limits in
MB, with 1 GB = 1024 MB shown in GB for reading.

| Service | Limit (GB) | Inside the limit |
|---|---|---|
| `postgres` | 1.6 | `shared_buffers` 448 MB, `work_mem` 6 MB, `maintenance_work_mem` 128 MB, `autovacuum_work_mem` 64 MB, 30 connections (`max_connections` 28 to 32), `temp_file_limit` 2 GB (`1,638 MB` limit vs `1,494 MB` worst case = `144 MB` margin, ADR-0093, ADR-0097) |
| `opensearch` | 1.8 | heap 1024 MB (min = max), `MaxDirectMemorySize` 256 MB, `mode: on_disk` binary-quantized HNSW vectors (Gap 138 / #42), logs moved to `loki`, rest is reclaimable page cache (ADR-0093) |
| `kafka` | 0.8 | heap 384 MB, metaspace 64 MB, direct 64 MB |
| `app` | 1.5 | heap 1024 MB, metaspace 192 MB, direct 128 MB, code cache 96 MB, stacks 64 MB, native 32 MB |
| `worker` | 1.3 | heap 640 MB, metaspace 160 MB, direct 96 MB, code cache 64 MB, stacks 32 MB, native 339 MB |
| `temporal` | 0.5 | Go memory limit 400 MB |
| `llm-embed` | 0.8 | weights about 460 MB (quantized 0.6B), daytime context strictly `1024` tokens with exact Qwen BPE overlapping chunks (ADR-0092, Gap 136 / #40), key-value cache about 112 MB, buffers about 100 MB |
| `llm-rerank` | 0.8 | same layout as `llm-embed` |
| `onnx` | 0.6 | models at most 350 MB, two intra-op threads, arena capped |
| `opa` | 0.15 | Go memory limit 120 MB |
| `grafana` | 0.25 | Go memory limit 200 MB |
| `prometheus` | 0.25 | retention by size (part 4 setting) |
| `otel-collector` | 0.1 | minimal custom `ocb` collector, Go `GOMEMLIMIT=70MiB`, memory limiter at 70 percent (Gap 249 / ADR-0097) |
| `loki` | 0.2 | single-binary monolithic mode, Go `GOMEMLIMIT=160MiB`, TSDB local store on `{DATA_ROOT}` (ADR-0093) |
| `tempo` | 0.2 | single-binary monolithic mode, Go `GOMEMLIMIT=160MiB`, local block store on `{DATA_ROOT}` (ADR-0093) |
| `aegis` | 0.4 | heap 192 MB, metaspace 96 MB, direct 32 MB, code cache 32 MB, stacks 16 MB, native 32 MB |
| **Always-on total** | **11.25** | |

The worker serves the online lookups moved from the app (GraphRAG, plan
verifier, episodic memory; about 0.3 GB) in both states (ADR-0076). Isolated
Z3 SMT plan verification (ADR-0054) runs sequentially inside the worker's
339 MB day native allowance (capped at 256 MB native RSS with
`policy.smt.timeout_ms`). Optional `pyroscope` runs strictly as an expanded-host
Compose override when `resources.cap_gb >= 20.0` (ADR-0093, ADR-0075).

## Heavy-window state

Inside the quiet hours of part 4 (and the weekend run, part 23), when
`resources.cap_gb < 20.0`, the scheduler stops `grafana`, `prometheus` and
`aegis`. Stopped, not paused: a paused container keeps its memory. **`loki`,
`tempo`, and `otel-collector` remain running 24/7 in every state** (ADR-0093)
because `loki` (`0.20 GB`) and `tempo` (`0.20 GB`) sit inside the `9.05 GB`
always-on base. On an expanded host (`resources.cap_gb >= 20.0`, ADR-0087),
`grafana`, `prometheus`, and `aegis` also stay running because `L + J + H <= C`
holds without stopping them. The worker restarts with one of two mutually
exclusive 3.7 GB heavy overrides (ADR-0087, ADR-0092):

| Service | Limit (GB) | Inside the limit |
|---|---|---|
| `postgres` (1.6), `opensearch` (1.8), `kafka` (0.8), `app` (1.5), `temporal` (0.5), `llm-embed` (0.8), `llm-rerank` (0.8), `onnx` (0.6), `opa` (0.15), `otel-collector` (0.1), `loki` (0.2), `tempo` (0.2) | as in the day state, total 9.05 | `loki` and `tempo` stay active 24/7 (ADR-0093) |
| `worker` (Heavy-JVM override) | 3.7 | In-process JVM profile: heap 2560 MB (`307 MB` online lookups + `<= 2,253 MB` job heap for `L21`–`L30`/`M6`–`M20` graph pre-compute, XGBoost4J, Smile), metaspace 160 MB, direct 128 MB, code cache 64 MB, stacks 32 MB, native 845 MB (3,789 MB total). CoreNLP subprocess profile (Gap 241 / ADR-0097): thin parent JVM (`-Xmx512m`, `816 MB` total parent RSS matching `worker-heavy-native.aot`) + isolated sequential Stanford CoreNLP child JVM (`Pass 1 -Xmx1100m <= 1,400 MB` RSS; `Pass 2 -Xmx1600m <= 1,900 MB` RSS -> `2,716 MB` peak `<= 3,788 MB` container cap, `1,072 MB` margin) |
| `worker` (Heavy-Native-AI override) | 3.7 | heap 512 MB (307 MB online lookup stubs + 205 MB orchestration), metaspace 128 MB, direct 96 MB, code cache 48 MB, stacks 32 MB, native 2,972 MB (3,788 MB total; sequential `llama.cpp` C++ jobs including `8,192`-token late chunking `C20.6` at ~1.20 GB RSS, ADR-0092) |
| **Total (either override)** | **12.75** | |

In **Heavy-JVM mode**, the largest job is the worker limit minus the online
lookups (0.3 GB) minus the JVM overhead (metaspace, direct, code cache, stacks:
0.4 GB), which is 3.0 GB (`2,253 MB` Java heap plus `845 MB` native memory).
In **Heavy-Native-AI mode**, the `307 MB` online lookup stubs stay in the
`512 MB` Java heap (leaving `205 MB` heap for job orchestration), and native
memory is capped at `2,972 MB` (`2.90 GB` binary) — so combined job footprint
fits within `resources.heavy_job_ceiling_gb` (`3.0 GB`), while pure-native
`llama.cpp` RSS is capped and chunked to at most `2.90 GB` (`2,972 MB`, minus
small JVM native overhead).
The AI and pipeline services (`llm-embed`, `llm-rerank`, `onnx`, `opa`) never
stop. Aegis intake queues on its Kafka topics while it is stopped and replays
when it starts. Scheduled self-healing playbooks (ADR-0068) run in `operations`
and episodic consolidation (ADR-0066) runs in `worker`, so neither requires
`aegis` to run during the heavy window (ADR-0087).

## Weekend test stage

The weekend full run (part 23) runs in the heavy-window state with the worker in
its day setting (1.3 GB), so no heavy worker job and a test stage never run
together. One stage runs at a time, in its own parent cgroup with `memory.max`
equal to `resources.test_stage_ceiling_gb`. A stage starts only the containers it
needs and tears them down before the next stage starts. The ceiling is 13.0 -
0.25 - 10.35 = 2.4 GB, and it covers the build JVM, the test JVMs and every
test container. A stage that needs more is split.

An agent build or test during a weekend stage (ADR-0080) runs after the stage
has torn down its containers at a checkpoint, which frees the stage cgroup. The
agent job then runs in the weekend state with the 10.35 GB of services and one
extra job of at most `resources.day_job_ceiling_gb`. The stage restarts from
its checkpoint when the agent job ends. A paused container is never used,
because it keeps its memory.

## Proof

Let C be the cap, H the proof headroom, L the sum of limits and J the largest
extra job.

| State | Sum of limits | Largest extra job | Headroom | Total | Result |
|---|---|---|---|---|---|
| Day | 11.25 | 1.5 (build, test, crawl, test forum or restore drill, in its own container) | 0.25 | 13.00 | holds, C = 13.00 |
| Weekend, agent job while the stage is torn down | 10.35 | 1.5 | 0.25 | 12.10 | holds, below C |
| Heavy window | 12.75 (9.05 + worker 3.7) | none: extra containers are excluded in this state | 0.25 | 13.00 | holds, C = 13.00 |
| Weekend test stage | 10.35 (9.05 + worker 1.3) | test stage, 2.4 | 0.25 | 13.00 | holds, C = 13.00 |

The day, heavy-window and test-stage rows reach the cap exactly, so no limit may rise without another falling.
The rule is checked by a script (Tier 2): L + J + H <= C for each state, with the
numbers read from the Compose files and the settings above. Memory the kernel
reclaims (page cache) is not counted as use, and the limits count only
non-reclaimable memory plus the cache each service is allowed to keep.

## Service internals

* Every JVM runs with `-XX:+ExitOnOutOfMemoryError`, explicit `-Xmx`,
  `-XX:MaxMetaspaceSize`, `-XX:MaxDirectMemorySize` and
  `-XX:ReservedCodeCacheSize` (values above, ADR-0044). `MaxRAMPercentage` is
  not used.
* The worker JVM cannot grow its heap after start. The heavy-window flags are in
  a separate Compose override, and the transition restarts the worker.
* The sum of heap, metaspace, direct, code cache, stacks and native of each JVM
  does not exceed its container limit in MB (1 GB = 1024 MB, so 3.7 GB is 3789
  MB after rounding up).
* PostgreSQL worst case (30 connections, Gap 250 / ADR-0097): `shared_buffers`
  448 MB + 30 sessions at 2 sort nodes of `work_mem` 6 MB (360 MB) +
  `maintenance_work_mem` 128 MB + three autovacuum workers at 64 MB (192 MB) +
  30-session overhead at 10 MB (300 MB) + WAL buffers and postmaster 66 MB =
  1494 MB, leaving 144 MB margin below the 1638 MB (`1.6 GB`) limit (ADR-0093,
  ADR-0097).
* OpenSearch off-heap vector safety (Gap 138 / #42, Gap 251 / ADR-0097):
  OpenSearch 3 HNSW vector indexes configure `mode: on_disk` with binary
  quantization in RAM, `knn.memory.circuit_breaker.limit` capped via
  `opensearch.knn.circuit_breaker_mb` (part 4), `bootstrap.memory_lock: false`,
  and `dynamic: strict` so blue/green double-index swaps (part 32) never exceed
  the `1.8 GB` container limit.
* Rootless Docker CI cgroup coordination & host limits (Gap 140 / #44, Gap 163 /
  #67, Gap 166 / #70, Gap 236, Gap 254 / ADR-0097): Because Linux systemd
  parents `user-<ci-uid>.slice` under `user.slice`, running CI jobs dynamically
  lowers `meanders.slice` `MemoryMax` by the active CI slice ceiling (`1.50 GB`
  day / `2.40 GB` test stage) so both top-level slices sum strictly to
  `<= resources.cap_gb` (`13.00 GB`); disk swap (`/swap.img`) is disabled while
  host-only `1 to 2 GB` `zram` protects Ubuntu and coding agents
  (`meanders.slice` stays strictly `MemorySwapMax=0`); every container sets
  `pids_limit`; and Stage B0.5 verifies `vm.max_map_count >= 262144`, `nofile`,
  and cgroup v2 `Delegate=memory cpu pids`.
* Active local coding-agent headroom (Gap 139 / #43): On a 16 GB host
  (`resources.cap_gb < 20.0`), when `resources.agent_active_pause_extra_jobs` is
  `true` and a local coding agent session is detected, the scheduler pauses
  optional extra-container day jobs (`J`) to protect the OS and coding agent
  from whole-host memory exhaustion.
* Apache AGE traversal cap & Virtual-Thread connection hygiene (Gap 149 / #53,
  Gap 153 / #57): Cypher hop depth is capped at `<= 3` so graph traversals stay
  within `work_mem = 6 MB`, and ArchUnit bans `@Transactional` across HTTP/RPC
  calls plus unbounded jOOQ `fetch()` / `SELECT` without `LIMIT` (Gap 217 / #121)
  ahead of HikariCP bulkheads.
* Model containers cap the context size, so the key-value cache cannot grow
  beyond its row. Weights plus cache plus buffers is about 672 MB (or 736 MB
  including ADR-0064's 64 MB LoRA adapter serving overhead) against 819 MB.
  Long posts (`> 1024` tokens) run `8,192`-token late chunking (`C20.6`)
  exclusively inside `Heavy-Native-AI` (`<= 2.90 GB` native RSS, ADR-0092).

## Kernel settings

* The parent cgroup has `memory.max` = 13 GB and `memory.swap.max` = 0.
* `memory.low` protects `postgres`, `opensearch`, `app` and `temporal` from
  reclaim by other services.
* `oom_score_adj` tiers follow ADR-0044. `oom_kill_disable` stays off, so the
  kernel ends only the container over its limit (part 4).
* Memory pressure (PSI) feeds the degradation ladder (ADR-0055). The ladder is
  never part of the proof: the proof holds with the ladder idle.

## Transitions

* **Enter the heavy window.** (1) Stop admitting jobs that need an extra
  container. (2) Wait for running extra containers to end. (3) Drain the worker
  between items and stop it. (4) When `resources.cap_gb < 20.0`, stop
  `grafana`, `prometheus` and `aegis` (skipped on an expanded host per
  ADR-0087). (5) Start the worker with the matching heavy override
  (`Heavy-JVM` or `Heavy-Native-AI`) and limit. The order keeps the parent
  total under the cap at every step.
* **Leave the heavy window.** (1) Checkpoint or finish the running job.
  (2) Stop the worker. (3) Start it with the day override. (4) When
  `resources.cap_gb < 20.0`, start `aegis`, `prometheus` and `grafana`.
* **Safe boot, direct heavy swap, & Z3 headroom (Gap 252 / ADR-0097):** Base
  Compose startup (`meanders-ctl compose up`) always boots `worker` in `day`
  mode first so a crash/reboot during quiet hours can never boot 16 day
  services alongside a `3.70 GB` heavy worker (`13.65 GB > 13.00 GB`). While in
  `ACTIVE` heavy state, the scheduler supports direct `SWITCHING_HEAVY` swaps
  between `Heavy-JVM` and `Heavy-Native-AI` (checkpointing and restarting only
  `worker`) without restarting `aegis`, `prometheus`, and `grafana`. Whenever
  Z3 SMT (`256 MB` native subprocess) runs inside `Heavy-Native-AI`, the
  scheduler reserves `256 MB` from `llama.cpp`'s native cap (`<= 2,716 MB` max
  RSS) so total `worker` memory stays strictly inside `3.70 GB`.
* **Enter the weekend or on-demand weekday `heavy` test-stage state (Gap 235 /
  ADR-0097):** The steps are those of the heavy window, except that step (5)
  starts the worker with the day override (1.3 GB), unlocking
  `resources.test_stage_ceiling_gb` (`2.4 GB`) for weekend stages `S1`–`S6`
  (including split `S3a`/`S3b`) and for on-demand weekday pushes needing
  OpenSearch, Kafka, or Temporal Testcontainers. **Leave** follows the heavy
  window leave sequence.
* A job that overruns the window end checkpoints and stops (part 22). It
  resumes in the next window.
* Online lookups during a worker restart wait up to 30 seconds with a retry
  (part 14 retry classes), then return a typed error.

## Job admission

* A job states its memory estimate and execution kind (`jvm` or `native_ai` for
  worker jobs; `extra_container` for builds, tests, crawl, test forum, and
  restore drills).
* In the day state, an extra-container job with an estimate above
  `resources.day_job_ceiling_gb` (`1.5 GB`) and at most
  `resources.test_stage_ceiling_gb` (`2.4 GB`) triggers either the **weekend
  test-stage state** or an on-demand **weekday `heavy` test-stage transition**
  (stopping `grafana`, `prometheus`, and `aegis` temporarily to unlock `2.4 GB`
  while keeping `worker` in day mode, ADR-0097 / Gap 235); an extra-container
  job above `resources.test_stage_ceiling_gb` is rejected at enqueue with
  `JobTooLarge` and must be split. A worker job above the worker's day room
  (`0.6 GB`) and up to `resources.heavy_job_ceiling_gb` (`3.0 GB`, `<= 2.90 GB`
  pure-native RSS, or `<= 2,716 MB` when Z3 SMT runs concurrently per Gap 252)
  waits for the heavy window; larger worker jobs are rejected immediately at
  enqueue with `JobTooLarge`.
* In the heavy window, the scheduler selects the matching 3.7 GB worker
  override (`Heavy-JVM` or `Heavy-Native-AI`, ADR-0087). A worker job above
  `resources.heavy_job_ceiling_gb` (`3.0 GB`, or pure-native RSS above
  `2.90 GB` in `Heavy-Native-AI` mode) is rejected at enqueue with a typed
  `JobTooLarge` error, and the owner or agent must chunk it (a GPU worker needs
  a new ADR, ADR-0076). The dashboard says why.
* Runtime guard, day state only. If the measured use of the always-on services
  alone exceeds the admission ceiling (the cap minus
  `scheduler.admission_headroom_pct`, 11.7 GB by default), the scheduler admits
  no extra-container job, the dashboard says "always-on memory above the
  ceiling", and a warning incident is raised. Otherwise measured parent use
  plus the estimate must be at most the ceiling. In the heavy window and in a
  weekend test stage the limits govern and the guard is not applied, because the
  worker or the test stage is the only job and its limit is fixed (counting it
  twice would block every heavy job).
* Backup, crawl, restore drill, builds and tests run in the day state, except
  the one agent job of ADR-0080 during a weekend stage (limit: the day job
  ceiling, one at a time; any other job waits). If one is still running when
  quiet hours begin, the window waits for it to end.
* Jobs above 3.0 GB are chunked or GPU-only. ADR-0059 (method synthesis),
  ADR-0062 (RLAIF judge), and ADR-0064 (LoRA training) are all chunked from
  their initial 3.5 GB estimates down to at most `3.0 GB` combined (`<= 2.90 GB`
  pure-native RSS in `Heavy-Native-AI` mode, ADR-0087).

## Verification

* Tier 2: the sum check above, on the Compose files.
* Tier 3: measured use per service under load stays within its limit, and the
  measured always-on total stays below the admission ceiling.
* Tier 3 chaos: for each service, kill it with `SIGKILL` and with a tight
  `-Xmx`, and check that only that container restarts.
* Tier 3: a full enter and leave transition, with the parent total sampled at
  each step.

## Test cases

1. Day limits sum to 11.25 GB and the proof row holds (REQ-34-003).
2. Compose files with a limit raised by 0.1 GB and none lowered, expect the sum
   check to fail (REQ-34-003).
3. Heavy-window limits sum to 12.75 GB (REQ-34-005).
4. Enter the window with a build running, expect the transition to wait (REQ-34-007).
   Start an agent build during a weekend stage, expect the stage to tear down
   first and the total never to pass 13.0 GB (REQ-34-016).
5. Stop test: after step 4 of entering, `grafana`, `prometheus` and `aegis` hold
   no memory (REQ-34-006).
6. A 3.2 GB worker job in the heavy window, expect `JobTooLarge` at enqueue
   (REQ-34-009).
7. A 2.0 GB extra-container build in the day state, expect it to trigger either
   an on-demand weekday `heavy` test-stage transition or the weekend test-stage
   state (ADR-0097 / Gap 235); a 2.6 GB extra-container build, expect
   `JobTooLarge` at enqueue (REQ-34-009).
8. Kill `postgres` with `SIGKILL`, expect only `postgres` to restart (REQ-34-010).
9. Worker with the day flags receives a job needing 2 GB heap, expect
   `ExitOnOutOfMemoryError` to end only the worker (REQ-34-008).
10. Aegis stopped for the window, 50 events queued, expect all replayed once
    after it starts (REQ-34-006).
11. A test stage that needs 3.0 GB, expect it to be split before it starts
    (REQ-34-014).
12. A test stage and a heavy worker job both queued, expect them to run one at a
    time (REQ-34-014).
13. Enqueue a 2.8 GB pure-native `llama.cpp` job in the heavy window, expect
    the scheduler to restart `worker` with the `Heavy-Native-AI` override and
    keep total memory at 12.75 GB (`<= 13.00 GB` with headroom) (REQ-34-017).
14. Set `resources.cap_gb` to `24.0` on an expanded host, expect `grafana`,
    `prometheus`, and `aegis` to stay running during the heavy window while
    `L + J + H <= C` holds (REQ-34-018).
15. Enter the heavy window on a 13.0 GB host, expect `loki` (`0.2 GB`) and
    `tempo` (`0.2 GB`) to remain running inside the `9.05 GB` base while
    `postgres` (`1.6 GB`) and `opensearch` (`1.8 GB`) stay within limit and
    total equals `12.75 GB` (`<= 13.00 GB` with headroom) (REQ-34-019).
16. Run staged Stanford CoreNLP Pass 1 (`<= 1,400 MB` child RSS) and Pass 2
    (`<= 1,900 MB` child RSS) inside the `Heavy-JVM` subprocess profile
    (`816 MB` thin parent + child `<= 2,716 MB <= 3,788 MB`), and run
    `8,192`-token late chunking (`C20.6` streaming `--pooling none`) inside
    `Heavy-Native-AI`, expect zero OOMs and daytime `llm-embed` strictly capped
    at `1,024` tokens / `0.80 GB` (REQ-34-020).
17. Run a blue/green OpenSearch vector swap with `mode: on_disk` binary
    quantization and Faiss circuit breaker (`opensearch.knn.circuit_breaker_mb`),
    verify top-level cgroup budget coordination (`meanders.slice` +
    `user-<ci-uid>.slice <= 13.00 GB`) with disk swap disabled and
    `meanders.slice` `MemorySwapMax=0`, and verify optional extra-container day
    jobs pause when a local coding agent is active on a 16 GB host (REQ-34-021).

## Edge cases

* A model container grows beyond its row because the context size was left
  unbounded: the Tier 2 check on the container arguments fails.
* The window ends while a job holds a lock: the job checkpoints and releases its
  lease before the worker stops (part 22).
* Memory measured above a service limit after a library upgrade: the Tier 3 test
  fails and this part changes first.
* A service is added: its limit comes from another service, and the sum check
  fails otherwise.
* Page cache fills the parent cgroup: reclaim happens and the use counter shows
  the cache. The alert uses non-reclaimable memory.
* A clock change moves the quiet hours: the scheduler reads the window once per
  minute and never starts a transition inside a transition.
* The Docker daemon restarts in the middle of a transition: the scheduler reads
  container state at start and resumes from the first incomplete step.

## Module contract

No public API and no data schema. The settings above are read by the
`jobs` module (scheduler). The Compose files are the only other consumer.

## Open questions

None. The owner chose staged weekend suites on the Dell (ADR-0079). The limits
are initial values, and the walking skeleton measures them.
