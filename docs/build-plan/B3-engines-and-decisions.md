# Stage B3 Build Plan: Engines, 700 Methods, Ranking, Ledger, Bridge, and XenForo Add-on

Status: Approved by the owner on 2026-12-04 (ADR-0088, ADR-0089, ADR-0091, ADR-0097, ADR-0098, ADR-0099)
Parent: [Build Plan Index](README.md), [Part 33](../spec/33-build-order-and-maintenance.md)
Entry gate: `B2-EXIT` passed at 100 percent.
Exit gate: `B3-EXIT` (all 103 tasks complete; all 700 methods verified; Slice 4, Slice 5, and Slice 6 BDD green; golden ranking baseline and `contracts/xenforo/vectors.json` green; 13 Stage B3 OpenFeature flags graduated; `100%` tests/coverage/PBT and `>= 90%` Java + PHP mutation score).

## Parallelism Map

* `B3-01` (`settings.yaml` extractor/codegen) and `B3-02` (engine SPIs) run first.
* All **70 one-family-per-task modules** (`B3-03`..`B3-22` for `C1`–`C20`, `B3-23`..`B3-52` for `L1`–`L30`, `B3-53`..`B3-72` for `M1`–`M20`) can run in parallel once `B3-02` passes (respecting `M1` before `M2`–`M20` runtime wiring, `C1`–`C20` independent per family except intra-module `C6 -> C5, C7` and `C19 -> C20`, and `L1`–`L30` independent per family with zero `contentmethods` imports per Part 25; never bundle 2 families in one session per ADR-0099). Each family task mechanically appends and verifies its single family block in `contracts/methods/settings.yaml` via `./gradlew -p backend extractMethodSettings -Pfamily=<FAM>`.
* `B3-73`..`B3-77`, `B3-79`, and `B3-80` (`ranking`) follow `B3-35` (`L13`), keeping `ranking` free of `meta` imports per Part 25; `B3-78` (`meta/autotuner/`) follows `B3-53`, `B3-55`, `B3-69`, `B3-71`, and `B3-76` (`meta -> ranking`); `B3-101` (`meta/synthesis/`, ADR-0059) follows `B3-78`.
* `B3-81`..`B3-85` (`ledger`) follow `B3-08` (`C6`), `B3-11` (`C9`), `B3-15` (`C13`), `B3-16` (`C14`), `B3-21` (`C19`), `B3-73`, and `B3-76`.
* `B3-86`..`B3-90` (`bridge`, gated on `B2-EXIT` and `B3-85` for sync) and `B3-91`..`B3-100` (`xenforo/` PHP add-on) run in parallel once `B3-87` (`contracts/xenforo/vectors.json`) lands.
* `B3-102`, `B3-103`, and `B3-EXIT` close the stage.

---

## Foundation: Settings Codegen and Engine SPIs (`B3-01` to `B3-02`)

### B3-01 Build deterministic `contracts/methods/settings.yaml` Gradle extractor, codegen, and parity verifier (Gap 245)
* **Stage:** `B3`
* **Depends On:** `B2-EXIT`
* **Owning Module / Paths:** `contracts/methods/settings.yaml` (schema header), `backend/buildSrc/src/main/kotlin/MethodSettingsExtractTask.kt`, `backend/buildSrc/src/main/kotlin/MethodSettingsCodegenTask.kt`, `backend/src/test/java/org/meanders/settings/MethodSettingsParityTest.java`
* **Required Reading:** `docs/spec/07-methods-framework.md`, `docs/spec/27-configuration-registry.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`, `docs/methods/C1-information-gain.md` (single format exemplar)
* **REQ IDs:** `REQ-07-047`, `REQ-07-048`, `REQ-07-049`
* **Deliverable:** Deterministic Gradle Kotlin extractor (`extractMethodSettings -Pfamily=<FAM>`), typed codegen (`MethodSettingsCodegenTask`), and Tier 2 parity verifier (`verifyMethodCatalog`) with unit tests on a compact fixture (`<= 300` lines/class, `<= 400` non-test lines total; never loads all 70 `docs/methods/*.md` files into agent context). Asserts 1-to-1 parity (`weight sums = 1.00`, `0 < floor < start <= ceiling <= share_cap`, zero cross-family duplicates) and emits typed Java setting records, OpenAPI schemas, and collapsible family-grouped UI metadata; each atomic family task `B3-03`..`B3-72` extracts and commits its own family's ~30-line YAML block.
* **Verification Commands:** `./gradlew -p backend verifyMethodCatalog :test --tests 'org.meanders.settings.MethodSettingsParityTest' -PtargetPackage='org.meanders.settings' :pitest` (`100%` pass, `>= 90%` mut).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-02 Implement `contentmethods`, `linkmethods`, and `meta` public `api/` SPIs, `internal/` `StructuredTaskScope` runners, and contract test harness
* **Stage:** `B3`
* **Depends On:** `B3-01`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/contentmethods/api/`, `backend/src/main/java/org/meanders/contentmethods/internal/`, `backend/src/main/java/org/meanders/linkmethods/api/`, `backend/src/main/java/org/meanders/linkmethods/internal/`, `backend/src/main/java/org/meanders/meta/api/`, `backend/src/main/java/org/meanders/meta/internal/`, `backend/src/test/java/org/meanders/methods/MethodContractHarness.java`, `backend/src/test/java/org/meanders/methods/MethodContractHarnessTest.java`
* **Required Reading:** `docs/spec/07-methods-framework.md`, `docs/spec/25-module-topology-and-drift-control.md`, `docs/adr/0091-700-method-catalog-bounded-weights-and-two-speed-execution.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-07-017`, `REQ-07-018`, `REQ-07-023`, `REQ-07-024`, `REQ-07-025`, `REQ-07-046`, `REQ-07-098`, `REQ-07-100`
* **Deliverable:** Cross-module pure stateless method SPIs exposed strictly under Part 25 `@NamedInterface("api")` packages (`contentmethods.api`, `linkmethods.api`, and the 5 typed `meta.api` roles `DiagnosticGuard`, `EvidenceEvaluator`, `SolverSubroutine`, `ProposalGenerator`, `AllocationPolicy`, Gap 244), module-private `internal/` bounded `StructuredTaskScope` execution runners, `"not run"` weight renormalization respecting M1.1 bounds, zero-`NaN` guards, OpenFeature flag checks, uniform Micrometer telemetry, and reusable `jqwik` + contract test harness with unit tests.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.methods.*' -PtargetPackage='org.meanders.contentmethods.api,org.meanders.contentmethods.internal,org.meanders.linkmethods.api,org.meanders.linkmethods.internal,org.meanders.meta.api,org.meanders.meta.internal' -PtargetTests='org.meanders.methods' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `255k` tokens (`<= 400k` cap; Mode B `GanitEvolve`).

---

## Content Engine Families `C1` to `C20` (`B3-03` to `B3-22`: 1 Atomic Task per Family = 200 Methods)

Every task in `B3-03`..`B3-22` implements all 10 methods (`<FAM>.1`..`<FAM>.10`) under `backend/src/main/java/org/meanders/contentmethods/<fam>/` + unit tests for every `Tests:` entry + `jqwik` bounds/determinism/no-`NaN` property tests + contract test + Mode B `GanitEvolve` (`100%` tests/coverage/PBT, `>= 90%` PITest mutation). Each task reads **only** `docs/spec/07-methods-framework.md`, its single family file `docs/methods/<FAM>-*.md`, and its single traceability file `docs/traceability/methods/<FAM>-*.md` (`140k` to `240k` tokens per task, `<= 400k` hard cap).

| Task ID | Stage | Depends On | Owning Module / Paths | Required Reading | REQ IDs | Deliverable | Verification Commands | Est. Context Budget |
|---|---|---|---|---|---|---|---|---|
| `B3-03` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c1/`, `contracts/methods/settings.yaml` | `docs/methods/C1-information-gain.md`, `docs/traceability/methods/C1-information-gain.md`, `docs/spec/07-methods-framework.md` | `REQ-C1-001`..`REQ-C1-012` | Implement `C1.1`–`C1.10` information gain scorers, unit + `jqwik` + contract tests (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C1 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c1.*' -PtargetPackage='org.meanders.contentmethods.c1' :jacocoTestCoverageVerification :pitest` | `190k` (Mode B) |
| `B3-04` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c2/`, `contracts/methods/settings.yaml` | `docs/methods/C2-claim-extraction.md`, `docs/traceability/methods/C2-claim-extraction.md`, `docs/spec/07-methods-framework.md` | `REQ-C2-001`..`REQ-C2-012` | Implement `C2.1`–`C2.10` claim extraction and verification scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C2 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c2.*' -PtargetPackage='org.meanders.contentmethods.c2' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-05` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c3/`, `contracts/methods/settings.yaml` | `docs/methods/C3-entity-extraction.md`, `docs/traceability/methods/C3-entity-extraction.md`, `docs/spec/07-methods-framework.md` | `REQ-C3-001`..`REQ-C3-012` | Implement `C3.1`–`C3.10` entity extraction including CoreNLP Pass 2 `C3.3` statistical coref (Gap 241; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C3 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c3.*' -PtargetPackage='org.meanders.contentmethods.c3' :jacocoTestCoverageVerification :pitest` | `215k` (Mode B) |
| `B3-06` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c4/`, `contracts/methods/settings.yaml` | `docs/methods/C4-topic-modeling.md`, `docs/traceability/methods/C4-topic-modeling.md`, `docs/spec/07-methods-framework.md` | `REQ-C4-001`..`REQ-C4-012` | Implement `C4.1`–`C4.10` topic modeling and cluster coherence scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C4 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c4.*' -PtargetPackage='org.meanders.contentmethods.c4' :jacocoTestCoverageVerification :pitest` | `200k` (Mode B) |
| `B3-07` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c5/`, `contracts/methods/settings.yaml` | `docs/methods/C5-query-intent.md`, `docs/traceability/methods/C5-query-intent.md`, `docs/spec/07-methods-framework.md` | `REQ-C5-001`..`REQ-C5-012` | Implement `C5.1`–`C5.10` query intent classification and separation scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C5 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c5.*' -PtargetPackage='org.meanders.contentmethods.c5' :jacocoTestCoverageVerification :pitest` | `190k` (Mode B) |
| `B3-08` | `B3` | `B3-02`, `B3-07`, `B3-09` | `backend/src/main/java/org/meanders/contentmethods/c6/`, `contracts/methods/settings.yaml` | `docs/methods/C6-cannibalization.md`, `docs/traceability/methods/C6-cannibalization.md`, `docs/spec/07-methods-framework.md` | `REQ-C6-001`..`REQ-C6-012` | Implement `C6.1`–`C6.10` cannibalization rules & `CO_RANKING_PACK` vs flip-flop check (Gaps 127, 245; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C6 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c6.*' -PtargetPackage='org.meanders.contentmethods.c6' :jacocoTestCoverageVerification :pitest` | `250k` (Mode B) |
| `B3-09` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c7/`, `contracts/methods/settings.yaml` | `docs/methods/C7-near-duplicate-similarity.md`, `docs/traceability/methods/C7-near-duplicate-similarity.md`, `docs/spec/07-methods-framework.md` | `REQ-C7-001`..`REQ-C7-012` | Implement `C7.1`–`C7.10` near-duplicate similarity and MinHash/SimHash scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C7 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c7.*' -PtargetPackage='org.meanders.contentmethods.c7' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-10` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c8/`, `contracts/methods/settings.yaml` | `docs/methods/C8-content-quality.md`, `docs/traceability/methods/C8-content-quality.md`, `docs/spec/07-methods-framework.md` | `REQ-C8-001`..`REQ-C8-012` | Implement `C8.1`–`C8.10` content quality, depth, and readability scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C8 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c8.*' -PtargetPackage='org.meanders.contentmethods.c8' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-11` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c9/`, `contracts/methods/settings.yaml` | `docs/methods/C9-rule-checking.md`, `docs/traceability/methods/C9-rule-checking.md`, `docs/spec/07-methods-framework.md` | `REQ-C9-001`..`REQ-C9-012` | Implement `C9.1`–`C9.10` hard article/link/anchor rule checks owning `article.min_anchor_words` (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C9 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c9.*' -PtargetPackage='org.meanders.contentmethods.c9' :jacocoTestCoverageVerification :pitest` | `225k` (Mode B) |
| `B3-12` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c10/`, `contracts/methods/settings.yaml` | `docs/methods/C10-natural-keywords.md`, `docs/traceability/methods/C10-natural-keywords.md`, `docs/spec/07-methods-framework.md` | `REQ-C10-001`..`REQ-C10-012` | Implement `C10.1`–`C10.10` natural keyword rules and naturalness scorer (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C10 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c10.*' -PtargetPackage='org.meanders.contentmethods.c10' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-13` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c11/`, `contracts/methods/settings.yaml` | `docs/methods/C11-answer-format.md`, `docs/traceability/methods/C11-answer-format.md`, `docs/spec/07-methods-framework.md` | `REQ-C11-001`..`REQ-C11-012` | Implement `C11.1`–`C11.10` answer-format and structural clarity scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C11 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c11.*' -PtargetPackage='org.meanders.contentmethods.c11' :jacocoTestCoverageVerification :pitest` | `185k` (Mode B) |
| `B3-14` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c12/`, `contracts/methods/settings.yaml` | `docs/methods/C12-freshness-and-decay.md`, `docs/traceability/methods/C12-freshness-and-decay.md`, `docs/spec/07-methods-framework.md` | `REQ-C12-001`..`REQ-C12-012` | Implement `C12.1`–`C12.10` freshness, seasonality, and decay scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C12 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c12.*' -PtargetPackage='org.meanders.contentmethods.c12' :jacocoTestCoverageVerification :pitest` | `190k` (Mode B) |
| `B3-15` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c13/`, `contracts/methods/settings.yaml` | `docs/methods/C13-opportunity-discovery.md`, `docs/traceability/methods/C13-opportunity-discovery.md`, `docs/spec/07-methods-framework.md` | `REQ-C13-001`..`REQ-C13-012` | Implement `C13.1`–`C13.10` opportunity discovery and tier classification scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C13 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c13.*' -PtargetPackage='org.meanders.contentmethods.c13' :jacocoTestCoverageVerification :pitest` | `205k` (Mode B) |
| `B3-16` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c14/`, `contracts/methods/settings.yaml` | `docs/methods/C14-query-and-page-matching.md`, `docs/traceability/methods/C14-query-and-page-matching.md`, `docs/spec/07-methods-framework.md` | `REQ-C14-001`..`REQ-C14-012` | Implement `C14.1`–`C14.10` multi-page canonical matching & zero-BM25 `C14.4` learned sparse matching (Gap 243; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C14 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c14.*' -PtargetPackage='org.meanders.contentmethods.c14' :jacocoTestCoverageVerification :pitest` | `220k` (Mode B) |
| `B3-17` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c15/`, `contracts/methods/settings.yaml` | `docs/methods/C15-question-and-answer.md`, `docs/traceability/methods/C15-question-and-answer.md`, `docs/spec/07-methods-framework.md` | `REQ-C15-001`..`REQ-C15-012` | Implement `C15.1`–`C15.10` Q&A thread-type and solution-post scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C15 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c15.*' -PtargetPackage='org.meanders.contentmethods.c15' :jacocoTestCoverageVerification :pitest` | `190k` (Mode B) |
| `B3-18` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c16/`, `contracts/methods/settings.yaml` | `docs/methods/C16-language-and-locale.md`, `docs/traceability/methods/C16-language-and-locale.md`, `docs/spec/07-methods-framework.md` | `REQ-C16-001`..`REQ-C16-012` | Implement `C16.1`–`C16.10` per-paragraph language/locale & CoreNLP English gating (Gap 259; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C16 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c16.*' -PtargetPackage='org.meanders.contentmethods.c16' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-19` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c17/`, `contracts/methods/settings.yaml` | `docs/methods/C17-content-safety.md`, `docs/traceability/methods/C17-content-safety.md`, `docs/spec/07-methods-framework.md` | `REQ-C17-001`..`REQ-C17-012` | Implement `C17.1`–`C17.10` safety, privacy, and non-content URL exclusion guards (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C17 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c17.*' -PtargetPackage='org.meanders.contentmethods.c17' :jacocoTestCoverageVerification :pitest` | `200k` (Mode B) |
| `B3-20` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c18/`, `contracts/methods/settings.yaml` | `docs/methods/C18-outcome-measurement.md`, `docs/traceability/methods/C18-outcome-measurement.md`, `docs/spec/07-methods-framework.md` | `REQ-C18-001`..`REQ-C18-012` | Implement `C18.1`–`C18.10` clean `data-meanders-*` click measurement and counterfactual lift (Gap 245; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C18 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c18.*' -PtargetPackage='org.meanders.contentmethods.c18' :jacocoTestCoverageVerification :pitest` | `225k` (Mode B) |
| `B3-21` | `B3` | `B3-02`, `B3-22` | `backend/src/main/java/org/meanders/contentmethods/c19/`, `contracts/methods/settings.yaml` | `docs/methods/C19-topic-planning.md`, `docs/traceability/methods/C19-topic-planning.md`, `docs/spec/07-methods-framework.md` | `REQ-C19-001`..`REQ-C19-012` | Implement `C19.1`–`C19.10` topic planning, mega-thread splitter radar intake, and cluster rules (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C19 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c19.*' -PtargetPackage='org.meanders.contentmethods.c19' :jacocoTestCoverageVerification :pitest` | `215k` (Mode B) |
| `B3-22` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/contentmethods/c20/`, `contracts/methods/settings.yaml` | `docs/methods/C20-structure-and-segmentation.md`, `docs/traceability/methods/C20-structure-and-segmentation.md`, `docs/spec/07-methods-framework.md` | `REQ-C20-001`..`REQ-C20-012` | Implement `C20.1`–`C20.10` segmentation, streaming `C20.6`, oversized `C20.7`, LexRank/MMR snippets (Gap 242; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=C20 verifyMethodCatalog :test --tests 'org.meanders.contentmethods.c20.*' -PtargetPackage='org.meanders.contentmethods.c20' :jacocoTestCoverageVerification :pitest` | `225k` (Mode B) |

---

## Linking Engine Families `L1` to `L30` (`B3-23` to `B3-52`: 1 Atomic Task per Family = 300 Methods)

Every task in `B3-23`..`B3-52` implements all 10 methods (`<FAM>.1`..`<FAM>.10`) under `backend/src/main/java/org/meanders/linkmethods/<fam>/` (including `Heavy-JVM` pre-compute lookup table jobs + live Vector API lookup scoring for `L21`–`L30` and Day 1–60 `"not run"` / zero-denominator guards per Gap 260) + unit tests + `jqwik` property tests + contract test + Mode B `GanitEvolve` (`100%` tests/coverage/PBT, `>= 90%` PITest mutation). Each task reads **only** `docs/spec/07-methods-framework.md`, its single family file `docs/methods/<FAM>-*.md`, and its single traceability file `docs/traceability/methods/<FAM>-*.md` (`150k` to `255k` tokens per task, `<= 400k` hard cap).

| Task ID | Stage | Depends On | Owning Module / Paths | Required Reading | REQ IDs | Deliverable | Verification Commands | Est. Context Budget |
|---|---|---|---|---|---|---|---|---|
| `B3-23` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l1/`, `contracts/methods/settings.yaml` | `docs/methods/L1-candidate-retrieval.md`, `docs/traceability/methods/L1-candidate-retrieval.md`, `docs/spec/07-methods-framework.md` | `REQ-L1-001`..`REQ-L1-012` | Implement `L1.1`–`L1.10` zero-BM25 ONNX Learned Sparse + dense RRF/MaxP retrieval (ADR-0052, Gap 243; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L1 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l1.*' -PtargetPackage='org.meanders.linkmethods.l1' :jacocoTestCoverageVerification :pitest` | `220k` (Mode B) |
| `B3-24` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l2/`, `contracts/methods/settings.yaml` | `docs/methods/L2-entity-based-linking.md`, `docs/traceability/methods/L2-entity-based-linking.md`, `docs/spec/07-methods-framework.md` | `REQ-L2-001`..`REQ-L2-012` | Implement `L2.1`–`L2.10` entity-based linking and KG neighborhood scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L2 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l2.*' -PtargetPackage='org.meanders.linkmethods.l2' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-25` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l3/`, `contracts/methods/settings.yaml` | `docs/methods/L3-link-graph-neighbors.md`, `docs/traceability/methods/L3-link-graph-neighbors.md`, `docs/spec/07-methods-framework.md` | `REQ-L3-001`..`REQ-L3-012` | Implement `L3.1`–`L3.10` link-graph neighbor scorers & 2/3-node clique penalty (Gap 145; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L3 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l3.*' -PtargetPackage='org.meanders.linkmethods.l3' :jacocoTestCoverageVerification :pitest` | `205k` (Mode B) |
| `B3-26` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l4/`, `contracts/methods/settings.yaml` | `docs/methods/L4-covisitation.md`, `docs/traceability/methods/L4-covisitation.md`, `docs/spec/07-methods-framework.md` | `REQ-L4-001`..`REQ-L4-012` | Implement `L4.1`–`L4.10` GA4 co-visitation and reader-path scorers with cold-start `"not run"` (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L4 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l4.*' -PtargetPackage='org.meanders.linkmethods.l4' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-27` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l5/`, `contracts/methods/settings.yaml` | `docs/methods/L5-destination-need.md`, `docs/traceability/methods/L5-destination-need.md`, `docs/spec/07-methods-framework.md` | `REQ-L5-001`..`REQ-L5-012` | Implement `L5.1`–`L5.10` destination need, orphan rescue, and crawl-priority scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L5 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l5.*' -PtargetPackage='org.meanders.linkmethods.l5' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-28` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l6/`, `contracts/methods/settings.yaml` | `docs/methods/L6-source-suitability.md`, `docs/traceability/methods/L6-source-suitability.md`, `docs/spec/07-methods-framework.md` | `REQ-L6-001`..`REQ-L6-012` | Implement `L6.1`–`L6.10` source-page authority and suitability scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L6 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l6.*' -PtargetPackage='org.meanders.linkmethods.l6' :jacocoTestCoverageVerification :pitest` | `190k` (Mode B) |
| `B3-29` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l7/`, `contracts/methods/settings.yaml` | `docs/methods/L7-sentence-selection.md`, `docs/traceability/methods/L7-sentence-selection.md`, `docs/spec/07-methods-framework.md` | `REQ-L7-001`..`REQ-L7-012` | Implement `L7.1`–`L7.10` sentence selection including zero-BM25 `L7.3` learned sparse overlap (Gap 243; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L7 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l7.*' -PtargetPackage='org.meanders.linkmethods.l7' :jacocoTestCoverageVerification :pitest` | `215k` (Mode B) |
| `B3-30` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l8/`, `contracts/methods/settings.yaml` | `docs/methods/L8-anchor-selection.md`, `docs/traceability/methods/L8-anchor-selection.md`, `docs/spec/07-methods-framework.md` | `REQ-L8-001`..`REQ-L8-012` | Implement `L8.1`–`L8.10` anchor selection, phrase-boundary check, and `article.min_anchor_words` guard read from `settings` without importing `contentmethods` (Part 25, Gaps 144, 245; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L8 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l8.*' -PtargetPackage='org.meanders.linkmethods.l8' :jacocoTestCoverageVerification :pitest` | `210k` (Mode B) |
| `B3-31` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l9/`, `contracts/methods/settings.yaml` | `docs/methods/L9-anchor-diversity.md`, `docs/traceability/methods/L9-anchor-diversity.md`, `docs/spec/07-methods-framework.md` | `REQ-L9-001`..`REQ-L9-012` | Implement `L9.1`–`L9.10` anchor uniqueness, style rotation, and site-wide exact-anchor cap (Gap 144; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L9 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l9.*' -PtargetPackage='org.meanders.linkmethods.l9' :jacocoTestCoverageVerification :pitest` | `205k` (Mode B) |
| `B3-32` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l10/`, `contracts/methods/settings.yaml` | `docs/methods/L10-placement-safety.md`, `docs/traceability/methods/L10-placement-safety.md`, `docs/spec/07-methods-framework.md` | `REQ-L10-001`..`REQ-L10-012` | Implement `L10.1`–`L10.10` placement safety rules, clean URLs, render-time tuple, and `[`/`]` rejection (Gaps 245, 255; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L10 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l10.*' -PtargetPackage='org.meanders.linkmethods.l10' :jacocoTestCoverageVerification :pitest` | `230k` (Mode B) |
| `B3-33` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l11/`, `contracts/methods/settings.yaml` | `docs/methods/L11-pacing-and-limits.md`, `docs/traceability/methods/L11-pacing-and-limits.md`, `docs/spec/07-methods-framework.md` | `REQ-L11-001`..`REQ-L11-012` | Implement `L11.1`–`L11.10` rolling link-velocity caps and cooldown rules (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L11 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l11.*' -PtargetPackage='org.meanders.linkmethods.l11' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-34` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l12/`, `contracts/methods/settings.yaml` | `docs/methods/L12-relevance-reranking.md`, `docs/traceability/methods/L12-relevance-reranking.md`, `docs/spec/07-methods-framework.md` | `REQ-L12-001`..`REQ-L12-012` | Implement `L12.1`–`L12.10` cross-encoder reranking and calibration signals (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L12 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l12.*' -PtargetPackage='org.meanders.linkmethods.l12' :jacocoTestCoverageVerification :pitest` | `205k` (Mode B) |
| `B3-35` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l13/`, `contracts/methods/settings.yaml` | `docs/methods/L13-learning-to-rank.md`, `docs/traceability/methods/L13-learning-to-rank.md`, `docs/spec/07-methods-framework.md` | `REQ-L13-001`..`REQ-L13-012` | Implement `L13.1`–`L13.10` 7 runtime scorers + `L13.7`/`L13.8` training losses + CPU surrogates `L13.5`/`L13.9` (Gaps 237, 244; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L13 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l13.*' -PtargetPackage='org.meanders.linkmethods.l13' :jacocoTestCoverageVerification :pitest` | `245k` (Mode B) |
| `B3-36` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l14/`, `contracts/methods/settings.yaml` | `docs/methods/L14-diversity-and-coverage.md`, `docs/traceability/methods/L14-diversity-and-coverage.md`, `docs/spec/07-methods-framework.md` | `REQ-L14-001`..`REQ-L14-012` | Implement `L14.1`–`L14.10` diversity, MMR, and topic coverage rerankers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L14 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l14.*' -PtargetPackage='org.meanders.linkmethods.l14' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-37` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l15/`, `contracts/methods/settings.yaml` | `docs/methods/L15-cannibalization-safe-linking.md`, `docs/traceability/methods/L15-cannibalization-safe-linking.md`, `docs/spec/07-methods-framework.md` | `REQ-L15-001`..`REQ-L15-012` | Implement `L15.1`–`L15.10` cannibalization-safe linking guards reading `CO_RANKING_PACK` from `kernel` snapshots without importing `contentmethods` (Part 25; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L15 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l15.*' -PtargetPackage='org.meanders.linkmethods.l15' :jacocoTestCoverageVerification :pitest` | `205k` (Mode B) |
| `B3-38` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l16/`, `contracts/methods/settings.yaml` | `docs/methods/L16-hub-and-cluster-structure.md`, `docs/traceability/methods/L16-hub-and-cluster-structure.md`, `docs/spec/07-methods-framework.md` | `REQ-L16-001`..`REQ-L16-012` | Implement `L16.1`–`L16.10` hub/pillar topology, sibling mesh (`cluster.sibling.required_links`), and clique guard (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L16 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l16.*' -PtargetPackage='org.meanders.linkmethods.l16' :jacocoTestCoverageVerification :pitest` | `205k` (Mode B) |
| `B3-39` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l17/`, `contracts/methods/settings.yaml` | `docs/methods/L17-link-health.md`, `docs/traceability/methods/L17-link-health.md`, `docs/spec/07-methods-framework.md` | `REQ-L17-001`..`REQ-L17-012` | Implement `L17.1`–`L17.10` link health, clean-BBCode `L17.5` edit records, soft-404, and rot triage (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L17 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l17.*' -PtargetPackage='org.meanders.linkmethods.l17' :jacocoTestCoverageVerification :pitest` | `215k` (Mode B) |
| `B3-40` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l18/`, `contracts/methods/settings.yaml` | `docs/methods/L18-feedback-learning.md`, `docs/traceability/methods/L18-feedback-learning.md`, `docs/spec/07-methods-framework.md` | `REQ-L18-001`..`REQ-L18-012` | Implement `L18.1`–`L18.10` feedback learning, IPS position debiasing, and owner-decision weighting (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L18 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l18.*' -PtargetPackage='org.meanders.linkmethods.l18' :jacocoTestCoverageVerification :pitest` | `210k` (Mode B) |
| `B3-41` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l19/`, `contracts/methods/settings.yaml` | `docs/methods/L19-exploration-and-cold-start.md`, `docs/traceability/methods/L19-exploration-and-cold-start.md`, `docs/spec/07-methods-framework.md` | `REQ-L19-001`..`REQ-L19-012` | Implement `L19.1`–`L19.10` exploration and Day 1–60 cold-start strategies (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L19 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l19.*' -PtargetPackage='org.meanders.linkmethods.l19' :jacocoTestCoverageVerification :pitest` | `195k` (Mode B) |
| `B3-42` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l20/`, `contracts/methods/settings.yaml` | `docs/methods/L20-explanation.md`, `docs/traceability/methods/L20-explanation.md`, `docs/spec/07-methods-framework.md` | `REQ-L20-001`..`REQ-L20-012` | Implement `L20.1`–`L20.10` plain-English truthful explanations, TreeSHAP attribution, and zero-leak checks (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L20 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l20.*' -PtargetPackage='org.meanders.linkmethods.l20' :jacocoTestCoverageVerification :pitest` | `215k` (Mode B) |
| `B3-43` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l21/`, `contracts/methods/settings.yaml` | `docs/methods/L21-foraging-and-pheromone-trails.md`, `docs/traceability/methods/L21-foraging-and-pheromone-trails.md`, `docs/spec/07-methods-framework.md` | `REQ-L21-001`..`REQ-L21-012` | Implement `L21.1`–`L21.10` biology foraging/pheromone pre-compute & live Vector API scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L21 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l21.*' -PtargetPackage='org.meanders.linkmethods.l21' :jacocoTestCoverageVerification :pitest` | `215k` (Mode B) |
| `B3-44` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l22/`, `contracts/methods/settings.yaml` | `docs/methods/L22-ecology-and-homeostasis.md`, `docs/traceability/methods/L22-ecology-and-homeostasis.md`, `docs/spec/07-methods-framework.md` | `REQ-L22-001`..`REQ-L22-012` | Implement `L22.1`–`L22.10` ecology/homeostasis scorers with `L22.4`/`L22.6` Day 1–60 `"not run"` guards (Gap 260; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L22 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l22.*' -PtargetPackage='org.meanders.linkmethods.l22' :jacocoTestCoverageVerification :pitest` | `220k` (Mode B) |
| `B3-45` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l23/`, `contracts/methods/settings.yaml` | `docs/methods/L23-neuro-vascular-morphogenesis.md`, `docs/traceability/methods/L23-neuro-vascular-morphogenesis.md`, `docs/spec/07-methods-framework.md` | `REQ-L23-001`..`REQ-L23-012` | Implement `L23.1`–`L23.10` neuro-vascular scorers with `L23.2` `min_transitions` cold-start guard (Gap 260; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L23 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l23.*' -PtargetPackage='org.meanders.linkmethods.l23' :jacocoTestCoverageVerification :pitest` | `220k` (Mode B) |
| `B3-46` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l24/`, `contracts/methods/settings.yaml` | `docs/methods/L24-diffusion-and-thermodynamics.md`, `docs/traceability/methods/L24-diffusion-and-thermodynamics.md`, `docs/spec/07-methods-framework.md` | `REQ-L24-001`..`REQ-L24-012` | Implement `L24.1`–`L24.10` physics diffusion/thermodynamics with `L24.4` `<= 500`-node dense cap + CG/Hutchinson fallback (Gap 260; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L24 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l24.*' -PtargetPackage='org.meanders.linkmethods.l24' :jacocoTestCoverageVerification :pitest` | `245k` (Mode B) |
| `B3-47` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l25/`, `contracts/methods/settings.yaml` | `docs/methods/L25-fields-gravity-and-mechanics.md`, `docs/traceability/methods/L25-fields-gravity-and-mechanics.md`, `docs/spec/07-methods-framework.md` | `REQ-L25-001`..`REQ-L25-012` | Implement `L25.1`–`L25.10` fields/gravity/mechanics with sparse Lanczos `L25.5` under `M5.4` cap (Gap 260; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L25 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l25.*' -PtargetPackage='org.meanders.linkmethods.l25' :jacocoTestCoverageVerification :pitest` | `230k` (Mode B) |
| `B3-48` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l26/`, `contracts/methods/settings.yaml` | `docs/methods/L26-waves-optics-and-percolation.md`, `docs/traceability/methods/L26-waves-optics-and-percolation.md`, `docs/spec/07-methods-framework.md` | `REQ-L26-001`..`REQ-L26-012` | Implement `L26.1`–`L26.10` waves/optics/percolation with `L26.9` Kuramoto Day 1–60 `"not run"` guard (Gap 260; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L26 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l26.*' -PtargetPackage='org.meanders.linkmethods.l26' :jacocoTestCoverageVerification :pitest` | `220k` (Mode B) |
| `B3-49` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l27/`, `contracts/methods/settings.yaml` | `docs/methods/L27-precedent-and-citation-authority.md`, `docs/traceability/methods/L27-precedent-and-citation-authority.md`, `docs/spec/07-methods-framework.md` | `REQ-L27-001`..`REQ-L27-012` | Implement `L27.1`–`L27.10` law precedent/citation authority scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L27 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l27.*' -PtargetPackage='org.meanders.linkmethods.l27' :jacocoTestCoverageVerification :pitest` | `210k` (Mode B) |
| `B3-50` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l28/`, `contracts/methods/settings.yaml` | `docs/methods/L28-evidence-burden-and-statutory-structure.md`, `docs/traceability/methods/L28-evidence-burden-and-statutory-structure.md`, `docs/spec/07-methods-framework.md` | `REQ-L28-001`..`REQ-L28-012` | Implement `L28.1`–`L28.10` law evidence-burden/statutory-structure scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L28 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l28.*' -PtargetPackage='org.meanders.linkmethods.l28' :jacocoTestCoverageVerification :pitest` | `210k` (Mode B) |
| `B3-51` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l29/`, `contracts/methods/settings.yaml` | `docs/methods/L29-cooperative-and-auction-allocation.md`, `docs/traceability/methods/L29-cooperative-and-auction-allocation.md`, `docs/spec/07-methods-framework.md` | `REQ-L29-001`..`REQ-L29-012` | Implement `L29.1`–`L29.10` game-theory cooperative/Shapley/VCG auction scorers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L29 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l29.*' -PtargetPackage='org.meanders.linkmethods.l29' :jacocoTestCoverageVerification :pitest` | `225k` (Mode B) |
| `B3-52` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/linkmethods/l30/`, `contracts/methods/settings.yaml` | `docs/methods/L30-equilibrium-and-evolutionary-dynamics.md`, `docs/traceability/methods/L30-equilibrium-and-evolutionary-dynamics.md`, `docs/spec/07-methods-framework.md` | `REQ-L30-001`..`REQ-L30-012` | Implement `L30.1`–`L30.10` equilibrium/evolutionary scorers with `L30.1/2/7/8` cold-start & Braess caps (Gap 260; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=L30 verifyMethodCatalog :test --tests 'org.meanders.linkmethods.l30.*' -PtargetPackage='org.meanders.linkmethods.l30' :jacocoTestCoverageVerification :pitest` | `240k` (Mode B) |

---

## Meta Engine Families `M1` to `M20` (`B3-53` to `B3-72`: 1 Atomic Task per Family = 200 Methods)

Every task in `B3-53`..`B3-72` implements all 10 methods (`<FAM>.1`..`<FAM>.10`) under `backend/src/main/java/org/meanders/meta/<fam>/` adhering strictly to `ADR-0036` (Apache Commons Statistics & Numbers for distributions/tests/special functions; Hipparchus strictly for matrices/solvers), Part 7's 5 typed SPI roles, Gap 260 cold-start/budget guards, unit + `jqwik` + contract tests, and Mode B `GanitEvolve` (`100%` tests/coverage/PBT, `>= 90%` PITest mutation). Each task reads **only** `docs/spec/07-methods-framework.md`, its single family file `docs/methods/<FAM>-*.md`, and its single traceability file `docs/traceability/methods/<FAM>-*.md` (`160k` to `255k` tokens per task, `<= 400k` hard cap).

| Task ID | Stage | Depends On | Owning Module / Paths | Required Reading | REQ IDs | Deliverable | Verification Commands | Est. Context Budget |
|---|---|---|---|---|---|---|---|---|
| `B3-53` | `B3` | `B3-02` | `backend/src/main/java/org/meanders/meta/m1/`, `contracts/methods/settings.yaml` | `docs/methods/M1-guardrails.md`, `docs/traceability/methods/M1-guardrails.md`, `docs/spec/07-methods-framework.md` | `REQ-M1-001`..`REQ-M1-012` | Implement `M1.1`–`M1.10` un-overridable guardrails including `guard.bounds.max_cluster_share` (Gap 261) & `M1.10` kill switch (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M1 verifyMethodCatalog :test --tests 'org.meanders.meta.m1.*' -PtargetPackage='org.meanders.meta.m1' :jacocoTestCoverageVerification :pitest` | `235k` (Mode B) |
| `B3-54` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m2/`, `contracts/methods/settings.yaml` | `docs/methods/M2-evidence.md`, `docs/traceability/methods/M2-evidence.md`, `docs/spec/07-methods-framework.md` | `REQ-M2-001`..`REQ-M2-012` | Implement `M2.1`–`M2.10` bounded statistical evidence (ADR-0036) & `M2.10` `ranking.audit.*` label guard (Gap 245; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M2 verifyMethodCatalog :test --tests 'org.meanders.meta.m2.*' -PtargetPackage='org.meanders.meta.m2' :jacocoTestCoverageVerification :pitest` | `230k` (Mode B) |
| `B3-55` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m3/`, `contracts/methods/settings.yaml` | `docs/methods/M3-search.md`, `docs/traceability/methods/M3-search.md`, `docs/spec/07-methods-framework.md` | `REQ-M3-001`..`REQ-M3-012` | Implement `M3.1`–`M3.10` clean-room Java TPE/coordinate/evolutionary hyperparameter search (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M3 verifyMethodCatalog :test --tests 'org.meanders.meta.m3.*' -PtargetPackage='org.meanders.meta.m3' :jacocoTestCoverageVerification :pitest` | `230k` (Mode B) |
| `B3-56` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m4/`, `contracts/methods/settings.yaml` | `docs/methods/M4-allocation.md`, `docs/traceability/methods/M4-allocation.md`, `docs/spec/07-methods-framework.md` | `REQ-M4-001`..`REQ-M4-012` | Implement `M4.1`–`M4.10` Thompson sampling, interleaving, shadow, and holdout allocation (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M4 verifyMethodCatalog :test --tests 'org.meanders.meta.m4.*' -PtargetPackage='org.meanders.meta.m4' :jacocoTestCoverageVerification :pitest` | `220k` (Mode B) |
| `B3-57` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m5/`, `contracts/methods/settings.yaml` | `docs/methods/M5-governance.md`, `docs/traceability/methods/M5-governance.md`, `docs/spec/07-methods-framework.md` | `REQ-M5-001`..`REQ-M5-012` | Implement `M5.1`–`M5.10` governance including `M5.1` `M1`–`M20` intra-cycle DAG & `M5.4` `family_budget_sec` (Gaps 244, 260; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M5 verifyMethodCatalog :test --tests 'org.meanders.meta.m5.*' -PtargetPackage='org.meanders.meta.m5' :jacocoTestCoverageVerification :pitest` | `240k` (Mode B) |
| `B3-58` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m6/`, `contracts/methods/settings.yaml` | `docs/methods/M6-bayesian-inference.md`, `docs/traceability/methods/M6-bayesian-inference.md`, `docs/spec/07-methods-framework.md` | `REQ-M6-001`..`REQ-M6-012` | Implement `M6.1`–`M6.10` Bayesian inference & empirical Bayes shrinkage (ADR-0036; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M6 verifyMethodCatalog :test --tests 'org.meanders.meta.m6.*' -PtargetPackage='org.meanders.meta.m6' :jacocoTestCoverageVerification :pitest` | `230k` (Mode B) |
| `B3-59` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m7/`, `contracts/methods/settings.yaml` | `docs/methods/M7-sequential-and-bandit-tuning.md`, `docs/traceability/methods/M7-sequential-and-bandit-tuning.md`, `docs/spec/07-methods-framework.md` | `REQ-M7-001`..`REQ-M7-012` | Implement `M7.1`–`M7.10` sequential & bandit policies with Commons Statistics `M7.6` inverse CDF (ADR-0036; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M7 verifyMethodCatalog :test --tests 'org.meanders.meta.m7.*' -PtargetPackage='org.meanders.meta.m7' :jacocoTestCoverageVerification :pitest` | `225k` (Mode B) |
| `B3-60` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m8/`, `contracts/methods/settings.yaml` | `docs/methods/M8-causal-and-counterfactual-checks.md`, `docs/traceability/methods/M8-causal-and-counterfactual-checks.md`, `docs/spec/07-methods-framework.md` | `REQ-M8-001`..`REQ-M8-012` | Implement `M8.1`–`M8.10` causal checks with `M8.10` Day 1–60 `"not run"` guard (ADR-0036, Gap 260; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M8 verifyMethodCatalog :test --tests 'org.meanders.meta.m8.*' -PtargetPackage='org.meanders.meta.m8' :jacocoTestCoverageVerification :pitest` | `235k` (Mode B) |
| `B3-61` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m9/`, `contracts/methods/settings.yaml` | `docs/methods/M9-conformal-calibration.md`, `docs/traceability/methods/M9-conformal-calibration.md`, `docs/spec/07-methods-framework.md` | `REQ-M9-001`..`REQ-M9-012` | Implement `M9.1`–`M9.10` conformal calibration & Commons Statistics `M9.10` KS audit (ADR-0036; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M9 verifyMethodCatalog :test --tests 'org.meanders.meta.m9.*' -PtargetPackage='org.meanders.meta.m9' :jacocoTestCoverageVerification :pitest` | `220k` (Mode B) |
| `B3-62` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m10/`, `contracts/methods/settings.yaml` | `docs/methods/M10-robust-and-nonparametric-stats.md`, `docs/traceability/methods/M10-robust-and-nonparametric-stats.md`, `docs/spec/07-methods-framework.md` | `REQ-M10-001`..`REQ-M10-012` | Implement `M10.1`–`M10.10` robust/nonparametric tests with Commons Statistics Wilcoxon/Mann-Whitney (ADR-0036; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M10 verifyMethodCatalog :test --tests 'org.meanders.meta.m10.*' -PtargetPackage='org.meanders.meta.m10' :jacocoTestCoverageVerification :pitest` | `220k` (Mode B) |
| `B3-63` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m11/`, `contracts/methods/settings.yaml` | `docs/methods/M11-information-theory-and-optimal-transport.md`, `docs/traceability/methods/M11-information-theory-and-optimal-transport.md`, `docs/spec/07-methods-framework.md` | `REQ-M11-001`..`REQ-M11-012` | Implement `M11.1`–`M11.10` optimal transport & `M11.8` Commons Numbers digamma + cold-start guard (ADR-0036, Gap 260; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M11 verifyMethodCatalog :test --tests 'org.meanders.meta.m11.*' -PtargetPackage='org.meanders.meta.m11' :jacocoTestCoverageVerification :pitest` | `235k` (Mode B) |
| `B3-64` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m12/`, `contracts/methods/settings.yaml` | `docs/methods/M12-time-series-and-state-space-control.md`, `docs/traceability/methods/M12-time-series-and-state-space-control.md`, `docs/spec/07-methods-framework.md` | `REQ-M12-001`..`REQ-M12-012` | Implement `M12.1`–`M12.10` Kalman/state-space & Commons Statistics `M12.10` chi-square audit (ADR-0036; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M12 verifyMethodCatalog :test --tests 'org.meanders.meta.m12.*' -PtargetPackage='org.meanders.meta.m12' :jacocoTestCoverageVerification :pitest` | `235k` (Mode B) |
| `B3-65` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m13/`, `contracts/methods/settings.yaml` | `docs/methods/M13-changepoint-and-anomaly-detection.md`, `docs/traceability/methods/M13-changepoint-and-anomaly-detection.md`, `docs/spec/07-methods-framework.md` | `REQ-M13-001`..`REQ-M13-012` | Implement `M13.1`–`M13.10` PELT/CUSUM/Isolation Forest changepoint & anomaly detectors (ADR-0036; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M13 verifyMethodCatalog :test --tests 'org.meanders.meta.m13.*' -PtargetPackage='org.meanders.meta.m13' :jacocoTestCoverageVerification :pitest` | `225k` (Mode B) |
| `B3-66` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m14/`, `contracts/methods/settings.yaml` | `docs/methods/M14-survival-and-decay-analysis.md`, `docs/traceability/methods/M14-survival-and-decay-analysis.md`, `docs/spec/07-methods-framework.md` | `REQ-M14-001`..`REQ-M14-012` | Implement `M14.1`–`M14.10` Kaplan-Meier, Cox, and Weibull survival/decay estimators (ADR-0036; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M14 verifyMethodCatalog :test --tests 'org.meanders.meta.m14.*' -PtargetPackage='org.meanders.meta.m14' :jacocoTestCoverageVerification :pitest` | `225k` (Mode B) |
| `B3-67` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m15/`, `contracts/methods/settings.yaml` | `docs/methods/M15-extreme-value-and-tail-risk-bounds.md`, `docs/traceability/methods/M15-extreme-value-and-tail-risk-bounds.md`, `docs/spec/07-methods-framework.md` | `REQ-M15-001`..`REQ-M15-012` | Implement `M15.1`–`M15.10` GEV/GPD/CVaR & `M15.5` Hill cold-start/0-div guard (ADR-0036, Gap 260; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M15 verifyMethodCatalog :test --tests 'org.meanders.meta.m15.*' -PtargetPackage='org.meanders.meta.m15' :jacocoTestCoverageVerification :pitest` | `225k` (Mode B) |
| `B3-68` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m16/`, `contracts/methods/settings.yaml` | `docs/methods/M16-convex-and-constrained-solvers.md`, `docs/traceability/methods/M16-convex-and-constrained-solvers.md`, `docs/spec/07-methods-framework.md` | `REQ-M16-001`..`REQ-M16-012` | Implement `M16.1`–`M16.10` simplex projection, prox, ADMM, and duality-gap solvers (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M16 verifyMethodCatalog :test --tests 'org.meanders.meta.m16.*' -PtargetPackage='org.meanders.meta.m16' :jacocoTestCoverageVerification :pitest` | `230k` (Mode B) |
| `B3-69` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m17/`, `contracts/methods/settings.yaml` | `docs/methods/M17-multi-objective-pareto-balancing.md`, `docs/traceability/methods/M17-multi-objective-pareto-balancing.md`, `docs/spec/07-methods-framework.md` | `REQ-M17-001`..`REQ-M17-012` | Implement `M17.1`–`M17.10` NSGA-II/hypervolume Pareto multi-objective balancing (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M17 verifyMethodCatalog :test --tests 'org.meanders.meta.m17.*' -PtargetPackage='org.meanders.meta.m17' :jacocoTestCoverageVerification :pitest` | `225k` (Mode B) |
| `B3-70` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m18/`, `contracts/methods/settings.yaml` | `docs/methods/M18-stochastic-control-and-optimal-stopping.md`, `docs/traceability/methods/M18-stochastic-control-and-optimal-stopping.md`, `docs/spec/07-methods-framework.md` | `REQ-M18-001`..`REQ-M18-012` | Implement `M18.1`–`M18.10` optimal stopping, SPRT, and stochastic control policies (`100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M18 verifyMethodCatalog :test --tests 'org.meanders.meta.m18.*' -PtargetPackage='org.meanders.meta.m18' :jacocoTestCoverageVerification :pitest` | `220k` (Mode B) |
| `B3-71` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m19/`, `contracts/methods/settings.yaml` | `docs/methods/M19-spectral-and-matrix-methods.md`, `docs/traceability/methods/M19-spectral-and-matrix-methods.md`, `docs/spec/07-methods-framework.md` | `REQ-M19-001`..`REQ-M19-012` | Implement `M19.1`–`M19.10` Ledoit-Wolf, sparse rSVD, `M19.5`/`M19.9` cold-start guards, & `M19.6` cluster caps (Gaps 260, 261; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M19 verifyMethodCatalog :test --tests 'org.meanders.meta.m19.*' -PtargetPackage='org.meanders.meta.m19' :jacocoTestCoverageVerification :pitest` | `250k` (Mode B) |
| `B3-72` | `B3` | `B3-53` | `backend/src/main/java/org/meanders/meta/m20/`, `contracts/methods/settings.yaml` | `docs/methods/M20-meta-learning-and-ensemble-stacking.md`, `docs/traceability/methods/M20-meta-learning-and-ensemble-stacking.md`, `docs/spec/07-methods-framework.md` | `REQ-M20-001`..`REQ-M20-012` | Implement `M20.1`–`M20.10` GPBO, stacking, and `M20.4` Commons Statistics normal EI (ADR-0036; `100%` cov, `>= 90%` mut). | `./gradlew -p backend extractMethodSettings -Pfamily=M20 verifyMethodCatalog :test --tests 'org.meanders.meta.m20.*' -PtargetPackage='org.meanders.meta.m20' :jacocoTestCoverageVerification :pitest` | `235k` (Mode B) |

---

## Ranking Module and Meta Autotuner (`B3-73` to `B3-80`: 8 Atomic Tasks)

### B3-73 Implement `ranking` feature store and two-level aggregation pipeline
* **Stage:** `B3`
* **Depends On:** `B3-02`, `B3-35`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ranking/features/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/ranking/features/`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/spec/07-methods-framework.md`, `docs/spec/25-module-topology-and-drift-control.md`
* **REQ IDs:** `REQ-08-009`, `REQ-08-080`
* **Deliverable:** Versioned feature store assembling per-family `[0, 1]` scores + orthogonalized feature inputs for `L13` GBDT, plus outer linear cold-start fallback consuming correlation-cluster share bounds from `settings`/`policy` without importing `meta` (preserving Part 25's acyclic `meta -> ranking` DAG; Gaps 244, 261).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ranking.features.*' -PtargetPackage='org.meanders.ranking.features' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode B `GanitEvolve`).

### B3-74 Implement `ranking` XGBoost4J/LightGBM trainers, `L13.5`/`L13.9` CPU surrogates, and deterministic replay
* **Stage:** `B3`
* **Depends On:** `B3-73`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ranking/train/`, `backend/src/test/java/org/meanders/ranking/train/`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/methods/L13-learning-to-rank.md`
* **REQ IDs:** `REQ-08-056`, `REQ-08-061`, `REQ-08-080`
* **Deliverable:** Isolated-process XGBoost4J + LightGBM ranker training with `L13.7`/`L13.8` loss objectives, CPU GBDT/linear surrogates for `L13.5`/`L13.9` (Gap 237), `L13.10` leakage validation, and `modelhub` registration with SHA-256 checksums.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ranking.train.*' -PtargetPackage='org.meanders.ranking.train' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `250k` tokens (`<= 400k` cap; Mode B `GanitEvolve`).

### B3-75 Implement `ranking` statistical evaluator, per-cluster non-regression, AI Overview CTR detector, and repro bundle exporter
* **Stage:** `B3`
* **Depends On:** `B3-74`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ranking/eval/`, `backend/src/test/java/org/meanders/ranking/eval/`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/adr/0036-amend-adr-0025-math-split-preview-and-ram-cap.md`
* **REQ IDs:** `REQ-08-032`, `REQ-08-033`, `REQ-08-036`, `REQ-08-066`, `REQ-08-079`
* **Deliverable:** Apache Commons Statistics paired bootstrap stratified by topic group + Holm correction + equivalence test, per-cluster non-regression guard, `ZERO_CLICK_SERP_SHIFT` detector, 30-day "Why Wasn't Page X Suggested?" veto log, and anonymized Minimal Numerical Repro Bundle exporter (Gaps 126, 142, 227, 231).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ranking.eval.*' -PtargetPackage='org.meanders.ranking.eval' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `245k` tokens (`<= 400k` cap; Mode B `GanitEvolve`).

### B3-76 Implement `ranking` shadow mode, team-draft interleaving, auto-promotion, and M1.3 rollback
* **Stage:** `B3`
* **Depends On:** `B3-75`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ranking/shadow/`, `backend/src/test/java/org/meanders/ranking/shadow/`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`
* **REQ IDs:** `REQ-08-037`, `REQ-08-038`, `REQ-08-039`, `REQ-08-040`, `REQ-08-041`
* **Deliverable:** Shadow challenger scoring (bounded CPU, never shown in ACP), team-draft interleaving crediting owner accepts, automatic `SHADOW -> ACTIVE` promotion respecting daily limit and Vacation Mode pauses, and M1.3 auto-rollback.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ranking.shadow.*' -PtargetPackage='org.meanders.ranking.shadow' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `225k` tokens (`<= 400k` cap; Mode B `GanitEvolve`).

### B3-77 Implement `ranking` split conformal prediction, active learning acquisition, and IPS position-bias propensities
* **Stage:** `B3`
* **Depends On:** `B3-75`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ranking/calibration/`, `backend/src/test/java/org/meanders/ranking/calibration/`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/adr/0046-conformal-prediction-layer.md`, `docs/adr/0047-active-learning-acquisition.md`, `docs/adr/0048-position-bias-click-modeling.md`
* **REQ IDs:** `REQ-08-067`, `REQ-08-068`, `REQ-08-069`, `REQ-08-070`, `REQ-08-071`, `REQ-08-072`
* **Deliverable:** Rolling split-conformal quantile sets + width-inflation alerts, uncertainty/diversity active-learning queue with 20% `RANDOM_CONTROL`, and clipped training-only IPS propensity weights (`ranking.conformal_prediction`, `ranking.active_learning`, `ranking.position_bias_ips`).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ranking.calibration.*' -PtargetPackage='org.meanders.ranking.calibration' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `245k` tokens (`<= 400k` cap; Mode B `GanitEvolve`).

### B3-78 Implement `meta` weekly multi-objective Pareto autotuner (`meta -> ranking`) and input/output drift monitors
* **Stage:** `B3`
* **Depends On:** `B3-53`, `B3-55`, `B3-69`, `B3-71`, `B3-76`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/meta/autotuner/`, `backend/src/test/java/org/meanders/meta/autotuner/`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/spec/25-module-topology-and-drift-control.md`, `docs/adr/0051-multi-objective-pareto-autotuner.md`
* **REQ IDs:** `REQ-08-045`, `REQ-08-053`, `REQ-08-054`, `REQ-08-055`, `REQ-08-073`, `REQ-08-074`
* **Deliverable:** Weekly offline TPE search (`M3`) + non-dominated Pareto frontier extraction (`M17`) + `M1.1`/`M19.6` cluster-share enforcement wired over `ranking.api` (following Part 25's `meta -> ranking` DAG) with persisted frontier snapshots, deterministic rollback, and daily PSI input/output drift monitors triggering retrain candidates.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.meta.autotuner.*' -PtargetPackage='org.meanders.meta.autotuner' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `240k` tokens (`<= 400k` cap; Mode B `GanitEvolve`).

### B3-79 Implement `ranking` budgeted test-time reasoning cascade (`Heavy-Native-AI` GBNF + Finalizer Pass)
* **Stage:** `B3`
* **Depends On:** `B2-02`, `B3-77`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ranking/cascade/`, `backend/src/test/java/org/meanders/ranking/cascade/`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/adr/0061-budgeted-test-time-reasoning-cascade.md`
* **REQ IDs:** `REQ-08-075`, `REQ-08-076`
* **Deliverable:** Hard-tail ambiguous-item router executing inside `Heavy-Native-AI` with `Q8_0` KV-cache, split thinking/verdict token budgets, GBNF structured verdicts, automatic Finalizer Pass on thinking exhaustion, 90-day trace logging, and base-ranker crash fallback.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ranking.cascade.*' -PtargetPackage='org.meanders.ranking.cascade' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `225k` tokens (`<= 400k` cap; Mode B `GanitEvolve`).

### B3-80 Implement `ranking` heavy-window local RLAIF judge harness with A/B swap bias check and quarantine
* **Stage:** `B3`
* **Depends On:** `B2-02`, `B3-75`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ranking/rlaif/`, `backend/src/test/java/org/meanders/ranking/rlaif/`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/adr/0062-rlaif-judge-harness.md`
* **REQ IDs:** `REQ-08-077`, `REQ-08-078`
* **Deliverable:** Versioned-rubric heavy-window local judge emitting decayed `RLAIF_JUDGE` labels (unconditionally outranked by `OWNER_DECISION`), 10% owner spot-audit routing, weekly A/B-swap/verbosity bias checks, and automatic `< 80%` agreement quarantine.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ranking.rlaif.*' -PtargetPackage='org.meanders.ranking.rlaif' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `220k` tokens (`<= 400k` cap; Mode B `GanitEvolve`).

---

## Ledger Module (`B3-81` to `B3-85`: 5 Atomic Tasks)

### B3-81 Implement `ledger` schema, sealed `page_state` / `article_state` lifecycles, and multi-page canonical lookup
* **Stage:** `B3`
* **Depends On:** `B2-05`, `B3-16`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ledger/domain/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/ledger/domain/`
* **Required Reading:** `docs/spec/09-ledger-and-planning.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`
* **REQ IDs:** `REQ-09-001`, `REQ-09-009`, `REQ-09-014`, `REQ-26-009`
* **Deliverable:** PostgreSQL `ledger` tables keyed with Gap 246 `(site_id, content_type, xenforo_id, page_number)` links, sealed `page_state` (`ACTIVE`, `HOLDING`, `GRADUATED`, `RETIRED`) and all 6 canonical Part 26 `article_state` states (`PLANNED`, `WRITTEN`, `PUBLISHED`, `NOT_FOUND`, `NOT_INDEXED`, `EXPIRED_PLAN` including `PUBLISHED -> NOT_INDEXED -> PUBLISHED`), and repository tests.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ledger.domain.*' -PtargetPackage='org.meanders.ledger.domain' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-82 Implement `ledger` legacy Google Sheet importer and 2-week parallel-run differ
* **Stage:** `B3`
* **Depends On:** `B3-81`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ledger/migration/`, `backend/src/test/java/org/meanders/ledger/migration/`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/09-ledger-and-planning.md`
* **REQ IDs:** `REQ-05-050`, `REQ-05-051`, `REQ-05-052`, `REQ-09-052`, `REQ-09-061`, `REQ-29-013`
* **Deliverable:** Idempotent `sheet_row_id` importer for the three legacy sheets, 2-week parallel-run divergence differ (`migration.parallel_run_weeks`), and clean switch-over retirement check.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ledger.migration.*' -PtargetPackage='org.meanders.ledger.migration' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `185k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-83 Implement `ledger` atomic `start_run`, `approve_plan`, topic reservations, and Vacation Mode expiry freeze
* **Stage:** `B3`
* **Depends On:** `B3-81`, `B3-08`, `B3-73`, `B3-76`, `B2-21`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ledger/planning/`, `backend/src/test/java/org/meanders/ledger/planning/`
* **Required Reading:** `docs/spec/09-ledger-and-planning.md`, `docs/spec/11-mcp-toolkit-and-policy.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`
* **REQ IDs:** `REQ-09-011`, `REQ-09-012`, `REQ-09-038`, `REQ-09-043`, `REQ-09-063`, `REQ-11-043`, `REQ-29-013`
* **Deliverable:** Atomic `start_run` + `approve_plan` gated by OPA and `100%` backfill completeness, the canonical 5-state sealed `Ledger reservation` lifecycle (`ACTIVE`, `RENEWED`, `RELEASED`, `EXPIRED`, `CONSUMED`) checked by duplicate/candidate queries, and Vacation Mode freezing expiry clocks without stopping sync (Gap 195).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ledger.planning.*' -PtargetPackage='org.meanders.ledger.planning' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-84 Implement `ledger` daily-mode and cluster-planning-mode workflows plus Writer Brief and Pre-Publish Draft Check APIs
* **Stage:** `B3`
* **Depends On:** `B3-83`, `B3-11`, `B3-15`, `B3-21`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ledger/workflow/`, `backend/src/test/java/org/meanders/ledger/workflow/`
* **Required Reading:** `docs/spec/09-ledger-and-planning.md`, `docs/spec/12-dashboard-and-design-system.md`
* **REQ IDs:** `REQ-09-039`, `REQ-09-040`, `REQ-09-041`, `REQ-09-056`, `REQ-12-078`
* **Deliverable:** Daily and cluster-planning candidate selection consuming `C6`/`C9`/`C13`/`C19`, one-click "Copy Writer Brief" Markdown generator (Gap 204), and read-only "Pre-Publish Draft Check" scorer (Gap 205, never auto-publishing per ADR-0006).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ledger.workflow.*' -PtargetPackage='org.meanders.ledger.workflow' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `235k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-85 Implement `ledger` REST/service contracts and Journey 7 BDD tests
* **Stage:** `B3`
* **Depends On:** `B3-82`, `B3-84`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/ledger/api/`, `backend/src/test/java/org/meanders/bdd/Slice5LedgerBddTest.java`
* **Required Reading:** `docs/spec/09-ledger-and-planning.md`, `docs/spec/29-test-strategy.md`
* **REQ IDs:** `REQ-09-047`, `REQ-29-013`, `REQ-32-005`
* **Deliverable:** `/api/v1/ledger/*` service and REST contracts plus executable Journey 7 Testcontainers BDD scenarios (Sheet migration, atomic `start_run`/`approve_plan`, OPA denial, reservation contention, `WRITTEN -> PUBLISHED` + `page_state`).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ledger.*' --tests 'org.meanders.bdd.Slice5*' -PtargetPackage='org.meanders.ledger' -PtargetTests='org.meanders.ledger,org.meanders.bdd' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `200k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

---

## Bridge Module (`B3-86` to `B3-90`: 5 Atomic Tasks)

### B3-86 Implement `bridge` full-request Ed25519 tuple signing and nonce/timestamp replay protection (Gap 253)
* **Stage:** `B3`
* **Depends On:** `B2-EXIT`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/bridge/signing/`, `backend/src/fuzz/java/org/meanders/bridge/Ed25519FuzzTest.java`, `backend/src/test/java/org/meanders/bridge/signing/`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/spec/28-failure-analysis.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-10-009`, `REQ-10-010`, `REQ-10-013`, `REQ-10-058`, `REQ-28-004`, `REQ-29-004`
* **Deliverable:** Full-request Ed25519 signing over the canonical 6-field newline-delimited tuple `METHOD\nPATH_AND_SORTED_QUERY\nPROTOCOL_VERSION\nTIMESTAMP\nNONCE\nSHA256(raw_body)` closing GET replay (Part 10, Gap 253), fresh-nonce retry semantics, key-ID rotation headers, and Jazzer fuzz target.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.bridge.signing.*' -PtargetPackage='org.meanders.bridge.signing' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `205k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-87 Author shared Java/PHP golden contract vectors (`contracts/xenforo/vectors.json`, Gap 209)
* **Stage:** `B3`
* **Depends On:** `B2-04`, `B3-86`
* **Owning Module / Paths:** `contracts/xenforo/vectors.json`, `backend/src/test/java/org/meanders/bridge/XenforoVectorParityTest.java`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/spec/32-evolution-strategy.md`
* **REQ IDs:** `REQ-10-018`, `REQ-10-058`, `REQ-32-005`, `REQ-32-007`
* **Deliverable:** Shared golden JSON vector suite proving exact cross-language Java/PHP parity on `\n`-normalized UTF-8 byte offsets with emojis/accents, BBCode AST safe/unsafe spans, post SHA-256 hashes, `(normalized_plain_anchor_tokens, occurrence_index)` matching, and Ed25519 full-request signatures.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.bridge.XenforoVectorParityTest' -PtargetPackage='org.meanders.bridge' :pitest` (`100%` pass, `>= 90%` mut).
* **Est. Context Budget:** `190k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-88 Implement `bridge` suggestion push, ordered `/feedback` transition replay into `ranking.api`, and first-party click ingest
* **Stage:** `B3`
* **Depends On:** `B3-76`, `B3-85`, `B3-86`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/bridge/sync/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/bridge/sync/`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/spec/25-module-topology-and-drift-control.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`
* **REQ IDs:** `REQ-10-005`, `REQ-10-006`, `REQ-10-038`, `REQ-25-003`, `REQ-26-009`, `REQ-26-015`
* **Deliverable:** Idempotent suggestion batch push respecting `meanders-ctl freeze-forum`, ordered transition-log `/feedback` poller (`PUSHED -> ACCEPTED -> APPLIED -> REVERTED | STALE | REJECTED`) replaying owner decisions into `ranking.api` (`bridge -> ranking`), and anonymous first-party aggregate click ingest (Gap 256).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.bridge.sync.*' -PtargetPackage='org.meanders.bridge.sync' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-89 Implement `bridge` paginated `/reconcile` post-restore handshake and bulk-URL-migration dispatch
* **Stage:** `B3`
* **Depends On:** `B3-88`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/bridge/reconcile/`, `backend/src/test/java/org/meanders/bridge/reconcile/`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/spec/31-runbooks.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-10-058`, `REQ-31-003`, `REQ-31-008`
* **Deliverable:** Paginated `/reconcile` client resolving split-brain placed-link discrepancies after Dell PITR restore (Gaps 173, 247) and chunked bulk URL-migration / unwrap job dispatch (Runbook 12).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.bridge.reconcile.*' -PtargetPackage='org.meanders.bridge.reconcile' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `195k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-90 Implement `bridge` WireMock/Testcontainers contract suite and Java-side Journey 8 BDD
* **Stage:** `B3`
* **Depends On:** `B3-87`, `B3-89`
* **Owning Module / Paths:** `backend/src/test/java/org/meanders/bdd/Slice6BridgeBddTest.java`
* **Required Reading:** `docs/spec/29-test-strategy.md`, `docs/spec/10-xenforo-add-on.md`
* **REQ IDs:** `REQ-29-014`
* **Deliverable:** WireMock + Testcontainers BDD scenarios covering Ed25519 push, timeout fresh-nonce retry, HTTP 409 `ReplayRejected`, ordered transition replay, stale/unsafe-block refusal, and `/reconcile` split-brain healing.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.bdd.Slice6*'` (`100%` pass).
* **Est. Context Budget:** `175k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

---

## XenForo PHP Add-on (`B3-91` to `B3-100`: 10 Atomic Tasks)

### B3-91 Scaffold `xenforo/` add-on, `composer.json` (`config.platform.php`), `ext-sodium` preflight, and Ed25519 `php://input` verifier
* **Stage:** `B3`
* **Depends On:** `B3-87`
* **Owning Module / Paths:** `xenforo/addon.json`, `xenforo/composer.json`, `xenforo/src/addons/Meanders/LinkBridge/Setup.php`, `xenforo/src/addons/Meanders/LinkBridge/Service/SignatureVerifier.php`, `xenforo/tests/SignatureVerifierTest.php`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/spec/33-build-order-and-maintenance.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-10-009`, `REQ-10-010`, `REQ-10-048`, `REQ-10-058`, `REQ-33-002`
* **Deliverable:** XenForo 2.3 add-on skeleton with `config.platform.php` live-PHP parity (Gap 208), PHPStan max + Infection (`>= 90%`), `ext-sodium` install preflight (Gap 187), and canonical raw `php://input` full-request Ed25519 tuple verifier with nonce replay table (Gap 253).
* **Verification Commands:** `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection` (`100%` tests, `>= 90%` mut).
* **Est. Context Budget:** `210k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-92 Implement `xenforo/` signed keyset-paginated delta and `xf_bb_code` registry endpoints (Gap 247)
* **Stage:** `B3`
* **Depends On:** `B3-91`
* **Owning Module / Paths:** `xenforo/src/addons/Meanders/LinkBridge/Api/Controller/DeltaController.php`, `xenforo/tests/DeltaControllerTest.php`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/10-xenforo-add-on.md`
* **REQ IDs:** `REQ-05-039`, `REQ-05-069`, `REQ-10-058`
* **Deliverable:** Read-only Ed25519-signed keyset-paginated delta endpoint running strictly under `XF\Visitor::with(0)` guest permissions returning `(post_id, thread_id, last_edit_date, message_state, discussion_state, node_id, solution_post_id, deletion_log)` plus `xf_bb_code` custom-tag metadata.
* **Verification Commands:** `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection` (`100%` tests, `>= 90%` mut).
* **Est. Context Budget:** `195k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-93 Implement `xenforo/` lossless BBCode AST, UTF-8 byte-offset inserter, and `Post\Editor` automated-edit hooks (Gap 255)
* **Stage:** `B3`
* **Depends On:** `B3-91`
* **Owning Module / Paths:** `xenforo/src/addons/Meanders/LinkBridge/Service/BbcodeInserter.php`, `xenforo/src/addons/Meanders/LinkBridge/Service/PostApplyService.php`, `xenforo/tests/BbcodeInserterTest.php`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/methods/L10-placement-safety.md`
* **REQ IDs:** `REQ-10-018`, `REQ-10-025`, `REQ-10-026`, `REQ-10-027`, `REQ-10-028`, `REQ-L10-010`
* **Deliverable:** `\n`-normalized UTF-8 byte-offset inserter storing clean `[URL="..."]anchor[/URL]` (rejecting `[`/`]` anchors, `[HEADING]`, custom `xf_bb_code`, hidden/unclosed tags, SHA-256 mismatch), using `XF\Service\Post\Editor` with `setIsAutomated()` + `silent = true` on locked/archived threads (Gap 109) and triggering cache/search-index invalidation (Gap 255).
* **Verification Commands:** `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection` (`100%` tests, `>= 90%` mut).
* **Est. Context Budget:** `240k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-94 Implement `xenforo/` render-time `data-meanders-*` HTML matcher and XF 2.4 `XFCP_Html` bypass (Gap 255)
* **Stage:** `B3`
* **Depends On:** `B3-93`
* **Owning Module / Paths:** `xenforo/src/addons/Meanders/LinkBridge/BbCode/RendererHtmlExtension.php`, `xenforo/tests/RendererHtmlExtensionTest.php`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`
* **REQ IDs:** `REQ-10-033`, `REQ-10-034`, `REQ-10-058`
* **Deliverable:** Render-time HTML extension attaching `data-meanders-id` and `data-meanders-model` to `<a>` elements by matching `(post_id, canonical_url, normalized_plain_anchor_tokens, occurrence_index)` against `APPLIED` records, cleanly bypassing on XF 2.4+ if `XFCP_Html` signature shifts instead of fatally crashing forum rendering.
* **Verification Commands:** `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection` (`100%` tests, `>= 90%` mut).
* **Est. Context Budget:** `205k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-95 Implement `xenforo/` Cloudflare/CSP-safe click listener (`isTrusted` + `beacon`) and zero-PII aggregate click counter (Gap 256)
* **Stage:** `B3`
* **Depends On:** `B3-94`
* **Owning Module / Paths:** `xenforo/js/meanders/link-tracker.js`, `xenforo/src/addons/Meanders/LinkBridge/Pub/Controller/ClickCounterController.php`, `xenforo/tests/ClickCounterTest.php`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/spec/05-data-and-integrations.md`
* **REQ IDs:** `REQ-05-030`, `REQ-10-033`, `REQ-10-035`, `REQ-10-058`
* **Deliverable:** External CSP-compatible click listener (no inline scripts, Cloudflare Rocket Loader safe) filtering `event.isTrusted === true`, firing GA4 `gtag(..., { transport_type: 'beacon' })` / `dataLayer`, plus optional anonymous zero-PII first-party aggregate click counter exposed on `/feedback` for GA4 `(other)` fallback.
* **Verification Commands:** `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection` (`100%` tests, `>= 90%` mut).
* **Est. Context Budget:** `195k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-96 Implement `xenforo/` surgical `[URL]` unwrap, exact Revert, and `XF\Job` chunked bulk operations (Gaps 102, 103, 247)
* **Stage:** `B3`
* **Depends On:** `B3-93`
* **Owning Module / Paths:** `xenforo/src/addons/Meanders/LinkBridge/Service/RevertService.php`, `xenforo/src/addons/Meanders/LinkBridge/Job/BulkLinkJob.php`, `xenforo/tests/RevertAndBulkJobTest.php`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/methods/L17-link-health.md`
* **REQ IDs:** `REQ-10-029`, `REQ-10-030`, `REQ-10-058`, `REQ-L17-005`
* **Deliverable:** Exact one-click Revert restoring original BBCode when untouched, surgical `[URL]` unwrap preserving later author edits (Gap 102), and chunked resumable `XF\Job` workers for bulk unwrap-all retirement (Gap 103) and bulk 301 URL migration without PHP timeouts or `1 MiB` payload overflows (Gap 247).
* **Verification Commands:** `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection` (`100%` tests, `>= 90%` mut).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-97 Implement `xenforo/` signed `/suggestions`, `/feedback`, and paginated `/reconcile` API controllers
* **Stage:** `B3`
* **Depends On:** `B3-91`, `B3-95`, `B3-96`
* **Owning Module / Paths:** `xenforo/src/addons/Meanders/LinkBridge/Api/Controller/BridgeController.php`, `xenforo/tests/BridgeControllerTest.php`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`
* **REQ IDs:** `REQ-10-005`, `REQ-10-037`, `REQ-10-057`, `REQ-10-058`, `REQ-26-009`
* **Deliverable:** Idempotent `suggestion_id` intake, ordered transition-log `/feedback` feed with cursor acknowledgment and aggregate click totals, and paginated `/reconcile` endpoint for post-restore split-brain healing.
* **Verification Commands:** `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection` (`100%` tests, `>= 90%` mut).
* **Est. Context Budget:** `205k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-98 Implement `xenforo/` ACP suggestion review queue UI with keyboard triage and admin local deep links
* **Stage:** `B3`
* **Depends On:** `B3-97`
* **Owning Module / Paths:** `xenforo/src/addons/Meanders/LinkBridge/Admin/Controller/QueueController.php`, `xenforo/src/addons/Meanders/LinkBridge/_output/templates/admin/`, `xenforo/tests/QueueControllerTest.php`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/spec/12-dashboard-and-design-system.md`
* **REQ IDs:** `REQ-10-020`, `REQ-10-021`, `REQ-10-023`, `REQ-10-024`, `REQ-10-051`, `REQ-10-058`
* **Deliverable:** Individual human-only ACP review queue (zero bulk-accept per ADR-0006), side-by-side summary + anchor editor + reason-code reject, `J`/`K`/`A`/`1`–`8` shortcuts with WCAG 2.1.4 disable/modifier toggle (Gap 248), non-color status icons (Gap 206), and admin-only local dashboard lineage deep link (Gap 200).
* **Verification Commands:** `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection` (`100%` tests, `>= 90%` mut).
* **Est. Context Budget:** `225k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-99 Implement `xenforo/` ACP Health Panel and `contracts/xenforo/vectors.json` PHP parity suite
* **Stage:** `B3`
* **Depends On:** `B3-94`, `B3-98`
* **Owning Module / Paths:** `xenforo/src/addons/Meanders/LinkBridge/Admin/Controller/HealthController.php`, `xenforo/tests/XenforoVectorParityTest.php`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/spec/32-evolution-strategy.md`
* **REQ IDs:** `REQ-10-039`, `REQ-10-040`, `REQ-10-041`, `REQ-10-058`, `REQ-32-005`
* **Deliverable:** ACP Health Panel showing queue lag, signature/key status, `ext-sodium` status, and recent failures, plus PHPUnit golden test verifying 100% parity against `contracts/xenforo/vectors.json` (Gap 209).
* **Verification Commands:** `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection` (`100%` tests, `>= 90%` mut).
* **Est. Context Budget:** `185k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-100 Wire Dockerized PHP/XenForo end-to-end bridge parity test (`bridge <-> xenforo/`)
* **Stage:** `B3`
* **Depends On:** `B3-90`, `B3-99`
* **Owning Module / Paths:** `backend/src/test/java/org/meanders/bdd/Slice6XenforoLiveContainerBddTest.java`
* **Required Reading:** `docs/spec/10-xenforo-add-on.md`, `docs/spec/29-test-strategy.md`
* **REQ IDs:** `REQ-29-014`
* **Deliverable:** End-to-end Testcontainers PHP test proving live Java `bridge` <-> real PHP add-on round-trip (Ed25519 push, BBCode apply with emoji offsets, render-time `data-meanders-*` output, Revert, surgical unwrap, and `/reconcile`).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.bdd.Slice6XenforoLiveContainerBddTest'` (`100%` pass).
* **Est. Context Budget:** `190k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

---

## Stage B3 Method Synthesis, Integration, Golden Baseline, Measurement, and Exit (`B3-101` to `B3-EXIT`)

### B3-101 Implement `meta` heavy-window self-improving method synthesis loop (`methods.synthesis_loop`, ADR-0059)
* **Stage:** `B3`
* **Depends On:** `B3-78`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/meta/synthesis/`, `backend/src/test/java/org/meanders/meta/synthesis/`
* **Required Reading:** `docs/spec/07-methods-framework.md`, `docs/spec/34-operating-profile-and-resource-budget.md`, `docs/adr/0059-self-improving-method-synthesis-loop.md`, `docs/adr/0087-heavy-worker-modes-and-budget-alignment.md`
* **REQ IDs:** `REQ-07-096`, `REQ-07-097`, `REQ-34-017`
* **Deliverable:** Heavy-window candidate method-proposal synthesis loop (`methods.synthesis_loop` flag + M1.10 kill switch) chunked strictly inside `Heavy-Native-AI` (`<= 2.90 GB` pure-native RSS, ADR-0087), emitting human-reviewed clean-room spec/ADR/patch proposals without runtime code execution (ADR-0067), verified on deterministic fixtures.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.meta.synthesis.*' -PtargetPackage='org.meanders.meta.synthesis' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `225k` tokens (`<= 400k` cap; Mode B `GanitEvolve`).

### B3-102 Implement Slice 4 BDD scenarios (Journeys 5, 6, 11) and lock golden ranking baseline
* **Stage:** `B3`
* **Depends On:** `B3-03`..`B3-80`, `B3-101`
* **Owning Module / Paths:** `backend/src/test/java/org/meanders/bdd/Slice4EnginesRankingBddTest.java`, `contracts/fixtures/golden-ranking/`
* **Required Reading:** `docs/spec/29-test-strategy.md`, `docs/spec/32-evolution-strategy.md`
* **REQ IDs:** `REQ-29-011`, `REQ-29-012`, `REQ-29-017`, `REQ-32-007`
* **Deliverable:** Executable Given/When/Then BDD suite covering Journey 5 (`C1`–`C20` content audits + empty-forum safety), Journey 6 (`L1`–`L30` end-to-end internal linking `< 2s` p95 + `llm-rerank` crash recovery), and Journey 11 (golden ranking, shadow/interleaving promotion, M1.3 rollback, M1.10 kill switch), locking deterministic golden fixtures.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.bdd.Slice4*'` (`100%` pass).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-103 Run Stage B3 latency and `Heavy-JVM` measurement report across all 700 methods
* **Stage:** `B3`
* **Depends On:** `B3-100`, `B3-102`
* **Owning Module / Paths:** `tools/measure/run-b3-measurements.sh`, `tools/measure/tests/test-b3-measurements.sh`, `docs/spikes/B3-measurement-report.md`
* **Required Reading:** `docs/spec/33-build-order-and-maintenance.md`, `docs/spec/34-operating-profile-and-resource-budget.md`, `docs/spec/07-methods-framework.md`
* **REQ IDs:** `REQ-07-098`, `REQ-07-100`, `REQ-33-003`
* **Deliverable:** Benchmark all 700 methods over the clean-room synthetic corpus proving `< 2s` p95 online linking over pre-computed lookup tables, `L24.4` `<= 500`-node + CG/Hutchinson stability, `M5.4` family CPU budgets, zero `NaN` on Day 1–60 cold start, and memory inside Part 34 ceilings.
* **Verification Commands:** `bash tools/measure/tests/test-b3-measurements.sh && bash tools/measure/run-b3-measurements.sh` (`100%` pass within Part 34 ceilings).
* **Est. Context Budget:** `165k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B3-EXIT Stage B3 Exit Gate Verification
* **Stage:** `B3`
* **Depends On:** `B3-01` through `B3-103`
* **Owning Module / Paths:** `docs/spikes/B3-exit-gate-report.md`
* **Required Reading:** `docs/spec/27-configuration-registry.md`, `docs/spec/29-test-strategy.md`, `docs/spec/33-build-order-and-maintenance.md`
* **REQ IDs:** `REQ-32-006`, `REQ-33-001`
* **Deliverable:** Verify Slice 4, Slice 5, and Slice 6 BDD green, golden ranking baseline and `contracts/xenforo/vectors.json` green, graduate all 13 Stage B3 build-rollout OpenFeature flags (`methods.synthesis_loop`, `ranking.conformal_prediction`, `ranking.active_learning`, `ranking.position_bias_ips`, `ranking.pareto_autotuner`, `ranking.interleaving_eval`, `ranking.rlaif_judge`, `ranking.reasoning_cascade`, `policy.smt_invariants`, `policy.owner_preference_model`, `policy.process_reward_verifier`, `search_model.world_model_mcts`, `search_model.synthetic_cold_start`, Part 27) with M1.10 kill-switch handoffs where required by Part 27, verify 100 percent unit/integration/PBT/coverage across Java and PHP, `>= 90` percent PITest and Infection mutation scores (`ADR-0098`), Modulith/ArchUnit green, and zero open P0/P1 issues before opening Stage `B4`.
* **Verification Commands:** `./gradlew -p backend verifyMethodCatalog check pitest`, `composer --working-dir=xenforo test && composer --working-dir=xenforo phpstan && composer --working-dir=xenforo infection`, `bash tools/hooks/check-readiness.sh --all`.
* **Est. Context Budget:** `100k` tokens (`<= 400k` cap).
