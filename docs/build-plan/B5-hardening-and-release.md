# Stage B5 Build Plan: Hardening and Release 1 Launch

Status: Approved by the owner on 2026-12-04 (ADR-0089, ADR-0091, ADR-0097, ADR-0098, ADR-0099)
Parent: [Build Plan Index](README.md), [Part 33](../spec/33-build-order-and-maintenance.md)
Entry gate: `B4-EXIT` passed at 100 percent.
Exit gate: `B5-EXIT` (all 7 Release Gates of Part 16 pass at 100 percent; 4-language mutation `>= 90%`; all 700 methods graduated and active; Runbooks 1–12 verified; SBOM + signatures produced; zero open P0/P1 issues).

## Parallelism Map

* `B5-01`..`B5-04` (4-language mutation audit, Jazzer fuzz soak, Gatling load, chaos/fault injection) can run sequentially inside weekend/heavy windows.
* `B5-05`..`B5-07` (Runbooks 1–12 verification, restore drill, N-1 Flyway rollback check) run next.
* `B5-08` (flag graduation & gain-rule eval) runs after `B5-01`, `B5-03`, and `B5-07`; `B5-09` (security/SBOM/license scans on the final flag-graduated tree) follows `B5-08`; `B5-10` (Cosign signing & offline cache mirroring) runs strictly after all pre-sign gate tasks `B5-01`..`B5-09` pass (`REQ-16-018`); `B5-11` and `B5-EXIT` finalize Release 1.
* `B5-12`..`B5-25` (enterprise linking SLO spikes, Gaps 262–265, plus enterprise judgement upgrades, Gaps 266–272, plus defect-reduction and airtight-review spikes, Gaps 273–275) run sequentially after `B4-EXIT` (`B5-12` -> `B5-13` -> `B5-14` -> `B5-15` -> `B5-16` -> `B5-17` -> `B5-18` -> `B5-19` -> `B5-20` -> `B5-21` -> `B5-22` -> `B5-23` -> `B5-24` -> `B5-25`) ahead of `B5-EXIT`.

---

### B5-01 Run full 4-language Tier 3 CI and Stage S4 mutation audit (`>= 90%` across Java, TS, PHP, shell)

* **Stage:** `B5`
* **Depends On:** `B4-EXIT`
* **Owning Module / Paths:** `docs/spikes/B5-mutation-audit-report.md`
* **Required Reading:** `docs/spec/15-quality-gates.md`, `docs/spec/29-test-strategy.md`, `docs/adr/0098-ninety-percent-mutation-bar-hundred-percent-all-other-gates.md`
* **REQ IDs:** `REQ-15-041`, `REQ-15-113`, `REQ-15-114`, `REQ-15-120`, `REQ-29-004`
* **Deliverable:** Complete Stage `S4` mutation run across all Java modules (`PITest`), TypeScript frontend & `pipeline/` (`StrykerJS`), PHP add-on (`Infection`), and shell hooks (`mutate-hooks.sh`) proving `>= 90%` (`gates.mutation.min_score`) everywhere and `100%` unit/integration/E2E/PBT/coverage pass.
* **Verification Commands:** `./gradlew -p backend check pitest :aegis:check :aegis:pitest`, `pnpm --dir frontend test && pnpm --dir frontend exec stryker run`, `pnpm --dir pipeline test && pnpm --dir pipeline exec stryker run`, `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection`, `bash tools/hooks/tests/run-all.sh && bash tools/hooks/tests/mutate-hooks.sh`.
* **Est. Context Budget:** `150k` tokens (`<= 400k` cap).

### B5-02 Execute Stage S5 Jazzer fuzzing soak across all 6 untrusted input boundaries

* **Stage:** `B5`
* **Depends On:** `B4-EXIT`
* **Owning Module / Paths:** `backend/src/fuzz/`, `docs/spikes/B5-fuzz-soak-report.md`
* **Required Reading:** `docs/spec/15-quality-gates.md`, `docs/spec/29-test-strategy.md`
* **REQ IDs:** `REQ-13-041`, `REQ-13-042`, `REQ-15-072`, `REQ-29-004`
* **Deliverable:** Time-bounded Jazzer fuzz soak across all 6 Part 29 untrusted input boundaries (XenForo BBCode AST parser and round-trip serializer; HTML/text sanitizer and tokenizer; Ed25519 signature/nonce verifier and add-on payload parser; MCP JSON-RPC argument parser and idempotency key canonicalizer; event upcaster chain and `schemaVersion` deserializer; OPA policy input serializer and allowlist `Redactor` filter) confirming 100 percent pass, bounded memory, zero uncaught exceptions, and persisted regression corpus.
* **Verification Commands:** `./gradlew -p backend fuzzTest` (`100%` pass, 0 crashes).
* **Est. Context Budget:** `145k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-03 Execute Stage S6 Gatling load test and `< 2s` p95 linking benchmark under `resources.cap_gb`

* **Stage:** `B5`
* **Depends On:** `B4-EXIT`
* **Owning Module / Paths:** `backend/src/gatling/`, `backend/src/test/java/org/meanders/load/GatlingSloAssertionTest.java`, `docs/spikes/B5-gatling-load-report.md`
* **Required Reading:** `docs/spec/16-release.md`, `docs/spec/29-test-strategy.md`, `docs/spec/34-operating-profile-and-resource-budget.md`
* **REQ IDs:** `REQ-14-044`, `REQ-14-046`, `REQ-16-012`, `REQ-29-006`, `REQ-34-001`
* **Deliverable:** Gatling load suite exercising dashboard, MCP, and 300-method linking endpoints concurrently under synthetic 60,000-thread scale proving Release Gate performance SLOs (`< 2s` p95 online scoring, zero OOMs, headroom strictly within `resources.cap_gb`), plus unit assertion tests on parsed Gatling reports.
* **Verification Commands:** `./gradlew -p backend gatlingRun :test --tests 'org.meanders.load.GatlingSloAssertionTest'` (`100%` SLO pass).
* **Est. Context Budget:** `175k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-04 Execute Stage S6 chaos and fault-injection suite (Journey 14 full + ISP/WAF/OOM/PSI drills)

* **Stage:** `B5`
* **Depends On:** `B5-03`
* **Owning Module / Paths:** `backend/src/test/java/org/meanders/chaos/`, `docs/spikes/B5-chaos-report.md`
* **Required Reading:** `docs/spec/14-reliability-and-operations.md`, `docs/spec/28-failure-analysis.md`, `docs/spec/29-test-strategy.md`
* **REQ IDs:** `REQ-14-041`, `REQ-14-042`, `REQ-14-043`, `REQ-28-002`, `REQ-28-003`, `REQ-29-020`
* **Deliverable:** Automated fault-injection suite testing `llm-rerank` `SIGKILL`, `opa` stop, `opensearch` stop mid-bulk, `app` kill mid-outbox, multi-hour ISP disconnect + staggered reconnect, Cloudflare `BlockedByWaf`, and PSI `L0`–`L4` escalation/step-down with 100 percent recovery.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.chaos.*'` (`100%` pass).
* **Est. Context Budget:** `195k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-05 Verify executable Runbooks 1 to 6 and execute Tier 4 Runbook 5 PITR restore drill

* **Stage:** `B5`
* **Depends On:** `B4-EXIT`
* **Owning Module / Paths:** `tools/runbooks/verify-runbooks-1-to-6.sh`, `tools/runbooks/tests/test-runbooks-1-to-6.sh`, `docs/spikes/B5-restore-drill-report.md`
* **Required Reading:** `docs/spec/31-runbooks.md`, `docs/spec/14-reliability-and-operations.md`
* **REQ IDs:** `REQ-31-001`..`REQ-31-004`, `REQ-31-008`, `REQ-29-019`
* **Deliverable:** Executable automated verification of Runbooks 1–6 (start via `meanders-ctl compose up -d`, stop/UPS, update/rollback, PITR restore, scratch restore drill proving RPO `<= 15m` / RTO `<= 4h`, OpenSearch watermark reindex, `/reconcile` handshake, privacy tombstone replay, and Runbook 6 disk-full shedding) with drill report saved to Aegis (Gap 219).
* **Verification Commands:** `bash tools/runbooks/tests/test-runbooks-1-to-6.sh && bash tools/runbooks/verify-runbooks-1-to-6.sh` (`100%` pass).
* **Est. Context Budget:** `205k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-06 Verify executable Runbooks 7 to 12 (OOM, stuck window, DLQ, Ed25519/KEK rotation, PC move, cold-OS bootstrap)

* **Stage:** `B5`
* **Depends On:** `B5-05`
* **Owning Module / Paths:** `tools/runbooks/verify-runbooks-7-to-12.sh`, `tools/runbooks/tests/test-runbooks-7-to-12.sh`, `docs/spikes/B5-runbooks-7-to-12-report.md`
* **Required Reading:** `docs/spec/31-runbooks.md`, `docs/spec/33-build-order-and-maintenance.md`
* **REQ IDs:** `REQ-31-005`..`REQ-31-008`, `REQ-33-004`
* **Deliverable:** Executable automated verification of Runbooks 7–12 including `SWITCHING_HEAVY` stuck-window recovery, dead-letter replay, zero-relogin KEK/DEK & Ed25519 rotation (Runbook 10), Compose PC move with drive-UUID re-bind (Runbook 11), bulk URL migration, and clean-OS cold bootstrap rehearsal (Runbook 12, Gap 232).
* **Verification Commands:** `bash tools/runbooks/tests/test-runbooks-7-to-12.sh && bash tools/runbooks/verify-runbooks-7-to-12.sh` (`100%` pass).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-07 Verify N-1 Flyway expand/contract rollback CI gate, event upcasters, and golden regression suite

* **Stage:** `B5`
* **Depends On:** `B4-EXIT`
* **Owning Module / Paths:** `pipeline/src/rollback-compat.ts`, `pipeline/tests/rollback-compat.test.ts`, `backend/src/test/java/org/meanders/evolution/EvolutionContractTest.java`
* **Required Reading:** `docs/spec/32-evolution-strategy.md`, `docs/spec/29-test-strategy.md`
* **REQ IDs:** `REQ-32-001`, `REQ-32-004`, `REQ-32-007`, `REQ-32-008`, `REQ-32-013`
* **Deliverable:** Automated N-1 release contract check against expand migrations (Gap 210), deterministic `v1 -> v2 -> v3` event upcaster replay, OpenSearch tombstone preservation on rollback, and zero-regression golden suite run.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.evolution.*'`, `pnpm --dir pipeline test && pnpm --dir pipeline exec stryker run` (`100%` pass, `>= 90%` mut).
* **Est. Context Budget:** `190k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-08 Graduate all 700 `methods.*` flags, evaluate the 3 gain-rule OpenFeature flags, and verify zero ungraduated rollout flags

* **Stage:** `B5`
* **Depends On:** `B5-01`, `B5-03`, `B5-07`
* **Owning Module / Paths:** `contracts/methods/settings.yaml`, `backend/src/main/java/org/meanders/settings/`, `backend/src/test/java/org/meanders/methods/Release1AllMethodsActiveTest.java`
* **Required Reading:** `docs/spec/07-methods-framework.md`, `docs/spec/27-configuration-registry.md`, `docs/spec/32-evolution-strategy.md`, `docs/adr/0091-700-method-catalog-bounded-weights-and-two-speed-execution.md`
* **REQ IDs:** `REQ-07-028`, `REQ-07-032`, `REQ-27-008`, `REQ-32-006`
* **Deliverable:** Remove all temporary `methods.<family>.<number>` development flags now that all 700 methods (`200 C + 300 L + 200 M`) are built and verified, evaluate the 3 gain-rule OpenFeature flags (`knowledge.rotate_embeddings`, `knowledge.complex_embeddings`, `retrieval.sparse_asymmetric` against `retrieval.late_interaction.min_gain`, graduating if gained or keeping documented `Release 1 + 1` removal date), and assert zero ungraduated build-rollout flags remain across the 18 stage-graduated flags while every method stays active, positive-floored (`> 0`), and owner-kill-switchable via `M1.10`.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.methods.Release1AllMethodsActiveTest' && ./gradlew -p backend check pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `180k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-09 Execute security vulnerability scans, CycloneDX SBOM generation, and ADR-0021 license compliance gate

* **Stage:** `B5`
* **Depends On:** `B5-08`
* **Owning Module / Paths:** `tools/release/verify-security-and-licenses.sh`, `tools/release/tests/test-security-and-licenses.sh`, `docs/spikes/B5-security-sbom-report.md`
* **Required Reading:** `docs/spec/13-security-and-privacy.md`, `docs/spec/16-release.md`, `docs/adr/0021-library-licences-and-versions.md`
* **REQ IDs:** `REQ-13-044`, `REQ-13-046`, `REQ-13-048`, `REQ-16-013`, `REQ-16-021`, `REQ-16-031`, `REQ-16-032`
* **Deliverable:** Run against the final flag-graduated tree proving zero unwaived High/Critical findings across OWASP Dependency-Check, Trivy, CodeQL, and gitleaks; CycloneDX SBOMs for Java, TS, PHP, and Compose images; automated license gate proving Smile uses GPLv3 core only (never `serve`/`studio`), CoreNLP/LGTM container boundaries, and ONNX Runtime MIT compliance.
* **Verification Commands:** `bash tools/release/tests/test-security-and-licenses.sh && bash tools/release/verify-security-and-licenses.sh` (`100%` pass).
* **Est. Context Budget:** `170k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-10 Sign release images/artifacts with encrypted key and populate offline `{BACKUP_HOST}` image/Sigstore cache

* **Stage:** `B5`
* **Depends On:** `B5-01` through `B5-09`
* **Owning Module / Paths:** `tools/release/sign-and-mirror.sh`, `tools/release/tests/test-sign-and-mirror.sh`
* **Required Reading:** `docs/spec/16-release.md`, `docs/spec/14-reliability-and-operations.md`, `docs/adr/0035-java-vendor-signing-and-sibling-links.md`
* **REQ IDs:** `REQ-14-014`, `REQ-16-011`, `REQ-16-018`, `REQ-16-022`, `REQ-16-027`, `REQ-16-029`, `REQ-16-049`
* **Deliverable:** Strictly gated on all pre-sign Release Gates 1–4, 6, and Gate 7 vulnerability/SBOM checks (`REQ-16-018`): reproducible double-build checksum verification of the application jar, add-on archive, and front-end bundle (`REQ-16-049`), Cosign/key artifact signing (using encrypted pipeline key per ADR-0035) with provenance attestations, SHA-256 checksum manifests, and mirroring pinned base images + Sigstore trust roots to `{BACKUP_HOST}` offline cache (Gap 177).
* **Verification Commands:** `bash tools/release/tests/test-sign-and-mirror.sh` (`100%` pass, `>= 90%` shell mut).
* **Est. Context Budget:** `165k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-11 Verify all 7 Part 16 Release Gates, offline break-glass kit, and maintenance calendar activation

* **Stage:** `B5`
* **Depends On:** `B5-10`
* **Owning Module / Paths:** `tools/release/check-release-gates.sh`, `tools/release/tests/test-release-gates.sh`, `docs/spikes/B5-release1-readiness-checklist.md`
* **Required Reading:** `docs/spec/16-release.md`, `docs/spec/23-aegis-and-quality-loop.md`, `docs/spec/33-build-order-and-maintenance.md`, `docs/spec/13-security-and-privacy.md`, `docs/adr/0100-global-heavy-run-failure-and-fault-blocking.md`
* **REQ IDs:** `REQ-13-069`, `REQ-16-007`..`REQ-16-013`, `REQ-16-042`, `REQ-23-094`, `REQ-33-004`
* **Deliverable:** Automated check verifying all 7 Part 16 Release Gates (1: every feature proven to work; 2: ranking quality `nDCG@10`; 3: `Precision@6`; 4: safety rules intact `L10`/`C17`/`C6`/`M1`; 5: digital signatures verified; 6: performance `p50`/`p95` + `resources.cap_gb`; 7: security vulnerabilities, CycloneDX SBOM, and signed provenance), green heavy-run gate (`MEANDERS_HEAVY_REQUIRE_STATE=1 bash tools/hooks/check-heavy-gate.sh`, ADR-0100), verified offline break-glass decryption kit (Gap 176), active weekly/monthly/quarterly/annual maintenance calendar reminders in Aegis, and zero ADR-0019 privacy leaks.
* **Verification Commands:** `bash tools/release/tests/test-release-gates.sh && bash tools/release/check-release-gates.sh` (`100%` pass).
* **Est. Context Budget:** `155k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-12 Prove link equity budget per strong source per week (Gap 262, `L11`)

* **Stage:** `B5`
* **Depends On:** `B4-EXIT`
* **Owning Module / Paths:** `docs/spikes/B5-equity-budget-report.md`
* **Required Reading:** `docs/spec/07-methods-framework.md`, `docs/spec/09-ledger-and-planning.md`, `docs/spec/10-xenforo-add-on.md`, `docs/methods/L11-pacing-and-limits.md`
* **REQ IDs:** `REQ-07-301`
* **Deliverable:** Spike report proving the `L11` rolling-week equity-budget veto with reason `VETOED_L11_EQUITY_BUDGET` against the part 27 budget settings.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-equity-budget-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-13 Prove orphan rescue SLA for new pages (Gap 263, `L5`)

* **Stage:** `B5`
* **Depends On:** `B5-12`
* **Owning Module / Paths:** `docs/spikes/B5-orphan-rescue-report.md`
* **Required Reading:** `docs/spec/07-methods-framework.md`, `docs/spec/09-ledger-and-planning.md`, `docs/spec/10-xenforo-add-on.md`, `docs/methods/L5-destination-need.md`, `docs/methods/L11-pacing-and-limits.md`
* **REQ IDs:** `REQ-07-302`
* **Deliverable:** Spike report proving the `L5` need boost plus daily rescue queue meets the orphan inlink SLA clock in the ledger.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-orphan-rescue-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-14 Prove freshness recrawl and rescore SLA at 60k-thread scale (Gap 264)

* **Stage:** `B5`
* **Depends On:** `B5-13`
* **Owning Module / Paths:** `docs/spikes/B5-freshness-sla-report.md`
* **Required Reading:** `docs/spec/07-methods-framework.md`, `docs/spec/09-ledger-and-planning.md`, `docs/spec/10-xenforo-add-on.md`, `docs/methods/L5-destination-need.md`, `docs/methods/L17-link-health.md`
* **REQ IDs:** `REQ-07-303`
* **Deliverable:** Spike report proving change-class priority queues hold crawl lag and rescore lag inside the part 27 freshness bars at 60,000-thread scale.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-freshness-sla-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-15 Prove broken-link detect and fix SLA (Gap 265, `L17`)

* **Stage:** `B5`
* **Depends On:** `B5-14`
* **Owning Module / Paths:** `docs/spikes/B5-broken-link-sla-report.md`
* **Required Reading:** `docs/spec/07-methods-framework.md`, `docs/spec/09-ledger-and-planning.md`, `docs/spec/10-xenforo-add-on.md`, `docs/methods/L17-link-health.md`
* **REQ IDs:** `REQ-07-304`
* **Deliverable:** Spike report proving `L17` probes raise findings and the reversible-edit fix workflow closes them inside the part 27 detect and fix bars.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-broken-link-sla-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-16 Prove offline slate judgement with doubly robust and SNIPS estimators (Gap 266)

* **Stage:** `B5`
* **Depends On:** `B5-15`
* **Owning Module / Paths:** `docs/spikes/B5-offpolicy-slate-report.md`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/methods/M8-causal-and-counterfactual-checks.md`, `docs/methods/M2-evidence.md`
* **REQ IDs:** `REQ-08-301`
* **Deliverable:** Spike report proving counterfactual slate estimates stay stable under clipping without live exposure.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-offpolicy-slate-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-17 Prove always-valid sequential testing with CUPED for SHADOW to ACTIVE promotion (Gap 267)

* **Stage:** `B5`
* **Depends On:** `B5-16`
* **Owning Module / Paths:** `docs/spikes/B5-sequential-cuped-report.md`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/methods/M4-allocation.md`, `docs/methods/M12-time-series-and-state-space-control.md`
* **REQ IDs:** `REQ-08-302`
* **Deliverable:** Spike report proving peeking-safe promotion bounds hold with variance reduction.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-sequential-cuped-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-18 Prove calibration with selective abstain (Gap 268)

* **Stage:** `B5`
* **Depends On:** `B5-17`
* **Owning Module / Paths:** `docs/spikes/B5-calibration-abstain-report.md`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/methods/M9-conformal-calibration.md`, `docs/methods/M2-evidence.md`
* **REQ IDs:** `REQ-08-303`
* **Deliverable:** Spike report proving calibrated chances with cost-aware pass on weak guesses.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-calibration-abstain-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-19 Prove uplift per page and topic for rescue priority (Gap 269)

* **Stage:** `B5`
* **Depends On:** `B5-18`
* **Owning Module / Paths:** `docs/spikes/B5-uplift-report.md`
* **Required Reading:** `docs/spec/21-search-model.md`, `docs/methods/M2-evidence.md`, `docs/methods/M8-causal-and-counterfactual-checks.md`
* **REQ IDs:** `REQ-21-301`
* **Deliverable:** Spike report proving heterogeneous lift ordering for rescue and pacing priority.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-uplift-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-20 Prove hierarchical reconciled forecasting (Gap 270)

* **Stage:** `B5`
* **Depends On:** `B5-19`
* **Owning Module / Paths:** `docs/spikes/B5-forecast-reconcile-report.md`
* **Required Reading:** `docs/spec/21-search-model.md`, `docs/methods/M12-time-series-and-state-space-control.md`, `docs/methods/M13-changepoint-and-anomaly-detection.md`
* **REQ IDs:** `REQ-21-302`
* **Deliverable:** Spike report proving topic forecasts sum to the site forecast with coherent intervals.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-forecast-reconcile-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-21 Prove slice finder with embedding and label health monitor (Gap 271)

* **Stage:** `B5`
* **Depends On:** `B5-20`
* **Owning Module / Paths:** `docs/spikes/B5-slice-finder-report.md`
* **Required Reading:** `docs/spec/14-reliability-and-operations.md`, `docs/methods/M13-changepoint-and-anomaly-detection.md`, `docs/methods/M9-conformal-calibration.md`
* **REQ IDs:** `REQ-14-301`
* **Deliverable:** Spike report proving automatic weak-slice discovery with drift and noise audit.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-slice-finder-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-22 Prove gain-gated teacher to student distillation (Gap 272)

* **Stage:** `B5`
* **Depends On:** `B5-21`
* **Owning Module / Paths:** `docs/spikes/B5-distillation-report.md`
* **Required Reading:** `docs/spec/06-language-and-retrieval.md`, `docs/methods/M2-evidence.md`, `docs/methods/M4-allocation.md`
* **REQ IDs:** `REQ-06-301`
* **Deliverable:** Spike report proving the ONNX student ships only when the gain rule passes.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-distillation-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-23 Prove changed-line mutation gate and flaky quarantine (Gap 273)

* **Stage:** `B5`
* **Depends On:** `B5-22`
* **Owning Module / Paths:** `docs/spikes/B5-changed-line-mutation-report.md`
* **Required Reading:** `docs/spec/15-quality-gates.md`, `tools/hooks/review-receipt.sh`
* **REQ IDs:** `REQ-15-301`
* **Deliverable:** Spike report proving the pre-push changed-line mutation gate and the Tier-3 flaky quarantine with auto-P0 and repro bundle.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-changed-line-mutation-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-24 Prove deterministic simulation and per-family mutation floors (Gap 274)

* **Stage:** `B5`
* **Depends On:** `B5-23`
* **Owning Module / Paths:** `docs/spikes/B5-deterministic-sim-report.md`
* **Required Reading:** `docs/spec/15-quality-gates.md`, `tools/hooks/review-receipt.sh`
* **REQ IDs:** `REQ-15-302`
* **Deliverable:** Spike report proving the seeded single-thread simulation and the per-family mutation floors that stop weak families hiding.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-deterministic-sim-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-25 Prove airtight review enforcement (Gap 275)

* **Stage:** `B5`
* **Depends On:** `B5-24`
* **Owning Module / Paths:** `docs/spikes/B5-airtight-reviews-report.md`
* **Required Reading:** `docs/spec/17-process-and-documentation.md`, `tools/hooks/review-receipt.sh`
* **REQ IDs:** `REQ-17-301`
* **Deliverable:** Spike report proving registrar signing, merge blocking on missing receipts, and daily orphan scans with auto-revert.
* **Verification Commands:** `bash tools/hooks/check-readiness.sh --all && test -f docs/spikes/B5-airtight-reviews-report.md`.
* **Est. Context Budget:** `120k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B5-EXIT Stage B5 Exit Gate and Release 1 Launch Sign-Off

* **Stage:** `B5`
* **Depends On:** `B5-01` through `B5-25`
* **Owning Module / Paths:** `docs/spikes/B5-exit-gate-report.md`
* **Required Reading:** `docs/spec/16-release.md`, `docs/spec/33-build-order-and-maintenance.md`
* **REQ IDs:** `REQ-16-018`, `REQ-16-042`, `REQ-16-050`, `REQ-33-001`
* **Deliverable:** Final Release 1 launch report certifying all 7 release gates green at 100 percent (4-language mutation `>= 90%` per ADR-0098), all 700 methods active, all 275 gaps verified, zero open P0/P1 issues, and production handoff ready for the owner.
* **Verification Commands:** `bash tools/release/check-release-gates.sh`, `bash tools/hooks/check-readiness.sh --all`, `bash tools/hooks/tests/run-all.sh`.
* **Est. Context Budget:** `100k` tokens (`<= 400k` cap).
