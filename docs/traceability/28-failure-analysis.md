# Traceability: part 28, Failure analysis

Status: Approved with its part (ADR-0044, ADR-0074) (format: [README](README.md))
Part: [28](../spec/28-failure-analysis.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-28-001 | Every integration adapter maps transport, timeout, auth, rate-limit, and schema errors to a sealed `DomainError` subtype, enforces bounded timeouts and circuit breakers, and fails closed when OPA or credentials are unavailable. | Rules | Test cases 1 and 12. | Two integrations fail simultaneously, expect separate grouped incidents with neither masking the other. | none yet |
| REQ-28-002 | All thirteen integrations (XenForo API, add-on channel, Search Console, Bing, PageSpeed/CrUX, status feed, PostgreSQL, OpenSearch, Kafka, Temporal, model containers, OPA, and `{BACKUP_HOST}`) implement the detection, effect, recovery, error contract, and automated fault tests in the failure matrix. | Integration failure matrix | Test cases 1 through 13. | Circuit breaker opens during a Temporal activity, expect backoff without holding a database lock. | none yet |
| REQ-28-003 | The system handles all seven pathological edge cases (empty forum, huge thread, clock jumps, duplicate content, partial restore, full disk, and expired credentials) without duplicate outputs, silent corruption, or unbounded memory growth. | Pathological edge cases | Test cases 14 through 20. | Fallback path also fails under saturation, expect fast typed error with no unbounded queue. | none yet |
