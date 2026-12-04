# ADR-0087: Heavy-window worker memory modes, 3.0 GB job cap, and degradation trigger alignment

Status: Accepted (amended in part by ADR-0092, ADR-0093, and ADR-0097: CoreNLP staged Heavy-JVM passes, 8k Heavy-Native-AI chunking, 24/7 Loki/Tempo, weekday heavy test-stage, safe day boot, SWITCHING_HEAVY, and Z3 headroom)
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the specification completion and
pipeline hardening plan on 2026-12-03. Drafted by an agent.

## Context

A cross-part audit of Part 34, Part 14, Part 23, and ADRs 0055, 0059, 0062,
0064, 0066, 0068, 0076, and 0078 uncovered five concrete memory-budget
contradictions:

1. Heavy `worker` in Part 34 allocated 2,560 MB Java heap and only 845 MB
   native memory while banning extra containers, which would OOM-kill native
   `llama.cpp` C++ jobs (2.5–3.0 GB native RAM).
2. ADR-0059 (Method synthesis loop, 3.5 GB) and ADR-0062 (RLAIF judge harness,
   3.5 GB) were missed when ADR-0078 chunked ADR-0064 (LoRA) to 3.0 GB, so they
   exceeded `resources.heavy_job_ceiling_gb` (3.0 GB).
3. Part 34 routed a 2.0 GB day build to wait for the heavy window, while the
   heavy window excludes all extra containers (deadlock/starvation).
4. ADR-0068 (Self-healing operations loop, 128 MB incremental heap) was assigned
   to `aegis` during overnight/weekend windows, when `aegis` is stopped and has
   only 192 MB total heap.
5. Part 14 triggered the ADR-0055 degradation ladder at raw 75–93% of 13 GB
   (9.75–12.09 GB), colliding with Part 34's proven healthy day and
   heavy-window states (11.25–12.75 GB).

## Decision

This ADR amends ADR-0055, ADR-0059, ADR-0062, ADR-0066, ADR-0068, ADR-0076, and
ADR-0078 in part, keeping the strict `L + J + H <= 13.00 GB` proof of Part 34.

1. **Two mutually exclusive heavy-window `worker` overrides (both 3.70 GB):**
   * **Heavy-JVM override** (for Java / XGBoost4J / Smile jobs): `-Xmx2560m`
     Java heap, `160 MB` metaspace, `128 MB` direct, `64 MB` code cache,
     `32 MB` stacks, `845 MB` native (`3,789 MB` total = `3.70 GB`).
   * **Heavy-Native-AI override** (for native `llama.cpp` C++ jobs such as
     ADR-0060 GraphRAG, ADR-0061 reasoning cascade, ADR-0062 RLAIF judge,
     ADR-0064 LoRA training, ADR-0065 synthetic cold-start, and ADR-0059
     synthesis): `-Xmx512m` Java heap (holding the `307 MB` online lookup stubs
     plus `205 MB` Java heap for job orchestration), `128 MB` metaspace,
     `96 MB` direct, `48 MB` code cache, `32 MB` stacks, `2,972 MB` native
     (`3,788 MB` total <= `3,788.8 MB` = `3.70 GB`). Combined job footprint
     (orchestration heap + native) fits within `resources.heavy_job_ceiling_gb`
     (`3.0 GB` = `3,072 MB`), while pure-native `llama.cpp` RSS is capped and
     chunked to at most `2.90 GB` (`2,972 MB`, minus small JVM native
     overhead).
   * Both overrides satisfy `9.05 + 3.70 + 0.25 = 13.00 GB` with zero extra
     containers.
2. **All heavy Dell jobs capped at `<= 3.0 GB` (and `<= 2.90 GB` pure-native
   RSS):** ADR-0059 (Method synthesis) and ADR-0062 (RLAIF judge) are chunked
   to fit within `resources.heavy_job_ceiling_gb` (`3.0 GB` total, `<= 2.90 GB`
   pure-native RSS in Heavy-Native-AI mode, matching ADR-0064 LoRA). Part 6,
   Part 7, and Part 8 are updated to cite Part 34 and drop all `3.5 GB` claims.
3. **Fix day extra-container routing (`1.5–2.4 GB`):** Extra containers in day
   state stay capped at `resources.day_job_ceiling_gb` (`1.5 GB`). A build or
   test container needing `> 1.5 GB` and `<= resources.test_stage_ceiling_gb`
   (`2.4 GB`) waits for the **weekend test-stage state** (never the heavy
   window). Anything above `2.4 GB` is rejected at enqueue with `JobTooLarge`
   and must be split.
4. **Move ADR-0068 self-healing execution to `operations` and ADR-0066
   consolidation to `worker`:** `aegis` stays a lightweight `0.40 GB`
   (`192 MB` heap) service that stops cleanly during heavy and weekend windows.
   Scheduled self-healing Temporal playbooks run inside `operations` (`app` /
   `worker`, which never stop) and post results to Kafka for `aegis` intake on
   restart. Episodic consolidation runs as a scheduled `worker` job.
5. **Align ADR-0055 degradation ladder trigger:** `reliability.degradation.thresholds_pct`
   (`75, 82, 88, 93`) measures **non-reclaimable utilization relative to the
   active state's available headroom** combined with **kernel memory PSI**
   (`meanders.cgroup.psi.some_avg10{resource="memory"}`), never raw percent of
   `13.0 GB`, so normal proven day/heavy-window workloads stay at `L0_FULL`.
6. **Expanded-host scaling rule (v2/v3):** When `resources.cap_gb >= 20.0` (on
   a 32 GB or 64 GB host), `grafana`, `prometheus`, and `aegis` remain running
   during heavy windows because the arithmetic proof `L + J + H <= C` holds
   without stopping them.

## Alternatives considered

* **Allow an extra 3.0 GB native AI container alongside `worker` in the heavy
  window:** Rejected; would violate `9.05 + 3.70 + 0.25 = 13.00 GB` unless
  `worker` were stopped completely, which would break online lookups moved to
  `worker` by ADR-0076.
* **Keep `aegis` running 24/7 by shrinking `worker` by 0.4 GB:** Rejected;
  would cut `resources.heavy_job_ceiling_gb` below 2.6 GB and break 3.0 GB
  chunked AI jobs.

## Consequences

* Every accepted job in Parts 1–34 and ADRs 0045–0068 fits strictly inside the
  13.00 GB arithmetic proof with zero OOM or deadlock contradictions.
* Part 4, Part 6, Part 7, Part 8, Part 11, Part 14, Part 21, Part 23, Part 27,
  and Part 34 are amended to cite Part 34 as SSOT.
