# ADR-0102: Narrow Rule 4 exception for `gcloud` CLI and optional ephemeral Spot VM guardrails

Status: Superseded by ADR-0107 (GCP and Spot VM infrastructure removed; replaced by AWS CodeBuild in `eu-west-1` and host-only AWS CLI v2)
Date: 2026-12-06
Decided by: Owner (thulaen), who approved on 2026-12-06 the host-side `gcloud`
operator CLI exception, the permanent Dell vs. Spot VM execution placement
matrix, and the 4-layer Spot VM never-left-running guardrails.
Drafted by an agent.
Amends: [ADR-0023](0023-docker-compose-deployment.md),
[ADR-0026](0026-infrastructure-decisions.md),
[ADR-0033](0033-dagger-pipeline.md)

## Context

`AGENTS.md` Rule 4 (`ADR-0023`) bans Python anywhere in the Meanders repository,
pipelines, Docker containers, and runtime services. During v1 benchmarking,
multi-worker Stage `B1`–`B5` sprints, and ongoing post-v1 (`v2`–`v4`)
development while live Meanders runs inside the Dell's 13 GB memory cap
(`resources.cap_gb`), the owner approved using Google Cloud's official `gcloud`
CLI on the Dell host alongside an optional on-demand GCP Spot VM in London
(`europe-west2`) so heavy parallel builds, Testcontainers, Playwright, full
mutation gates, and compute-heavy weekend suites can run off-box without
starving or risking the production Dell host.

Google's official `gcloud` CLI distribution bundles its own self-contained
`bundled-python3-unix` runtime under the SDK directory. Without an explicit,
bounded ADR exception, installing `gcloud` on the Dell host or defining an
ephemeral Spot VM execution matrix would conflict with `ADR-0023` Rule 4,
`ADR-0026` local infrastructure boundaries, and `ADR-0033` pipeline rules.

## Decision

1. **Narrow Rule 4 (`ADR-0023`) exception for host-side `gcloud` CLI only.**
   * Google's official `gcloud` CLI and its self-contained
     `bundled-python3-unix` runtime are permitted strictly as a host-side
     operator CLI installed under `/srv/data/meanders/tools/google-cloud-sdk`
     with `CLOUDSDK_CONFIG` under `/srv/data/meanders/cache/gcloud` (off the OS
     drive per `ADR-0013` and outside the repository per `ADR-0019`).
   * Repository code, helper scripts (`tools/`), Docker images, `compose/`,
     `pipeline/`, `backend/`, `frontend/`, `xenforo/`, and all runtime services
     remain **100% Python-free**. No agent or script may invoke Python directly
     outside `gcloud`'s internal CLI launcher, and `check-staged.sh` continues to
     block all `.py`/`.pyw` files and Python shebangs in the repository.

2. **Permanent Dell vs. On-Demand Spot VM execution placement matrix (`v1` and `v2`–`v4`).**
   * The Dell remains the primary production host and offline CI fallback.
   * When active, the on-demand Spot VM runs in London (`europe-west2`), is kept
     `TERMINATED` at \$0/hour compute between runs, persists an 80 GB
     `pd-balanced` disk with toolchain and 7-day-pruned Gradle caches plus the
     80% disk guard, and resizes cleanly between `e2-standard-16` (16 vCPU /
     64 GB RAM) and `e2-custom-32-65536` (32 vCPU / 64 GB RAM):

   | Host | Permanent workload placement (`v1` build and ongoing `v2`–`v4` dev) |
   |---|---|
   | **Dell host (always local)** | Tier 1 pre-commit, readiness, privacy, and documentation checks; review receipts; cached `clean check` (~0.6 s). |
   | **Dell host (when free; offloaded post-v1)** | Single-module dev loop and scoped PITest (~40 s) while the Dell is free; offloaded to Spot VM post-v1 when the live production stack occupies the Dell's 13 GB budget (`resources.cap_gb`). |
   | **Dell-only (never cloud)** | Hardware and cgroup memory-budget proofs (`B1-19`, `B4-27`), Runbooks 1–12 backup and UPS drills, and any task touching encrypted real-site secrets (`ADR-0019`). |
   | **On-demand Spot VM (`europe-west2`, `e2-standard-16` / `e2-custom-32-65536`)** | Offloaded heavy compile, Testcontainers, Playwright/`axe-core`, and full 4-language mutation CI execution for parallel 3–4x Dell-authored dev sprints (`B1-10+`, `B2`, `B3` 70 engines, `B4`, and ongoing `v2`–`v4` feature sprints, keeping the Dell's rootless runner as offline fallback so production Dell RAM stays protected); compute-heavy weekend stages (`S2`–`S6` integration, full mutation, Jazzer fuzzing soak, Gatling load, Playwright journeys, and chaos tests), syncing only the redacted `status.json` verdict (and clean-room patches where offloaded sprints return diffs for local Dell review receipts) back to the Dell. |

3. **Four mandatory Spot VM guardrails (`ADR-0026` / `ADR-0033` addendum).**
   Every Spot VM provisioning and execution flow MUST enforce all **four**
   mandatory guardrails:
   1. **Four-layer auto-shutdown (Never-Left-Running Protection):**
      * **Layer 1 (GCP max-run cap):** `--max-run-duration=2h` paired with
        `--instance-termination-action=STOP` so GCP stops the VM even if the
        operator disconnects.
      * **Layer 2 (In-VM idle timer):** OS-level 15-minute idle `systemd`
        poweroff timer (`meanders-idle-shutdown.timer`) inside the VM image.
      * **Layer 3 (Explicit immediate stop):** Explicit
        `gcloud compute instances stop` immediately after benchmark, CI, or
        sprint wave completion.
      * **Layer 4 (Dell-side host reaper):** Dell-side host reaper
        (`meanders-spot-reaper.timer`) sweeping every 10 minutes and
        auto-stopping any running `meanders-*` Spot VM if idle or disconnected
        for `>= 20` minutes or running `>= 90` minutes total uptime.
   2. **80% disk-usage cache pruner (`meanders-disk-guard`):**
      * Automatically prunes Docker/BuildKit images and build cache, temp
        directories, and Gradle caches before builds and every 5 minutes via
        cron or systemd timer whenever `/` disk usage reaches `>= 80%`.
   3. **7-day Gradle cache pruning retention:**
      * Because the 80 GB `pd-balanced` disk is preserved while `TERMINATED`
        between runs, it retains the pinned toolchain and 7-day-pruned Gradle
        caches (`Cleanup.DEFAULT` retention policy) while still bounded by
        `meanders-disk-guard`.
   4. **Zero real-site secrets or identifying data (`ADR-0019`):**
      * Only a clean-room source archive (`git archive`) may be transferred to
        the Spot VM, and only the redacted `status.json` verdict (plus
        clean-room diffs for local Dell review receipts) returns to the Dell.
      * Zero OAuth tokens, SSH/API keys, SOPS/age secrets, site domains, forum
        topic lists, or real GCP project names may appear in the repository or
        on the Spot VM.

## Alternatives considered

* **Keep zero host Python tools and ban `gcloud` entirely:** Rejected by the
  owner; prevents operating optional ephemeral GCP Spot VMs cleanly from the
  Dell without brittle manual web-console clicks.
* **Leave the Spot VM running continuously or rely on manual shutdown only:**
  Rejected; risks runaway cloud billing and violates the 4-layer
  never-left-running protection.
* **Recreate the Spot VM disk from scratch on every run:** Rejected; loses the
  pinned toolchain and 7-day-pruned Gradle caches on the `TERMINATED` disk and
  wastes bandwidth on every run.

## Consequences

* **Easier:** Both v1 (`B1`–`B5`) and ongoing `v2`–`v4` sprints, heavy
  Testcontainers/Playwright suites, and weekend `S2`–`S6` heavy stages scale
  cleanly onto 16–32 vCPU / 64 GB Spot VMs with predictable cost caps, \$0/hour
  idle compute while `TERMINATED`, and zero RAM contention on the production
  Dell host.
* **Harder:** Operator setup must verify `gcloud` stays isolated under
  `/srv/data/meanders/tools/google-cloud-sdk`, `meanders-spot-reaper.timer` is
  active on the Dell, and real GCP project identifiers or SOPS secrets never
  enter the repository or Spot VM (`ADR-0019`).
* **To revisit:** Re-verify `meanders-disk-guard` thresholds, reaper intervals,
  and Spot VM sizing (`e2-standard-16` vs. `e2-custom-32-65536`) if Stage
  `B4`/`B5` or `v2`–`v4` soak and load targets change.
