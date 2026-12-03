# Traceability: part 32, Evolution strategy

Status: Approved with its part (ADR-0077) (format: [README](README.md))
Part: [32](../spec/32-evolution-strategy.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-32-001 | All database migrations follow the four-phase expand/contract lifecycle across releases; single-step destructive SQL is blocked by a Tier 2 linter. | 1. Expand/contract database migrations | Test case 1. | Rollback occurs during Switch phase, expect previous release to run cleanly against expanded schema. | none yet |
| REQ-32-002 | OpenSearch index changes use versioned physical indexes behind read/write aliases with atomic `_aliases` swap and retention of the previous index for the rollback window. | 2. Search index alias blue/green | Test case 2. | Rollback after alias swap, expect atomic swap back to retained previous index without reindexing. | none yet |
| REQ-32-003 | The `modelhub` registry stores model version, SHA-256 digest, training snapshot, and feature schema version; queries read pinned versions and mismatched or corrupted artifacts are blocked from `ACTIVE`. | 3. Model and feature registry | Test case 3. | Model digest verification fails on startup, expect promotion and load blocked. | none yet |
| REQ-32-004 | Every event carries a `SchemaVersion` and historical versions are transformed by pure, deterministic chained upcasters verified by a Tier 2 replay test. | 4. Event `schemaVersion` and deterministic upcasters | Test case 4. | Dead-letter event skips two schema versions, expect sequential `v1 -> v2 -> v3` upcast. | none yet |
| REQ-32-005 | HTTP APIs live under `/api/v1`, breaking changes introduce `/api/v2` while keeping `/api/v1` for one release, and Tier 2 runs OpenAPI diff and `reference/plugin` consumer contract tests. | 5. API `/api/v1` policy and consumer contracts | Test case 5. | Optional field added to `/api/v1` response, expect contract test to pass. | none yet |
| REQ-32-006 | Feature flags follow the `INTRODUCE -> VERIFY -> PROMOTE -> REMOVE` lifecycle and a Tier 2 gate fails if any flag passes its `removal_date`. | 6. Feature flag lifecycle (ADR-0028) | Test case 6. | Expired flag has an accepted extension ADR, expect gate to allow until new date. | none yet |
| REQ-32-007 | The permanent golden regression suite (holdout ranking, event replay, approval files, JMH/memory benchmarks) must pass with zero regressions before release promotion. | 7. Permanent golden regression suite | Test case 7. | Legitimate NDCG improvement occurs, expect explicit baseline update commit with run id. | none yet |
