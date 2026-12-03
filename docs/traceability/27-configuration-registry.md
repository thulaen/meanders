# Traceability: part 27, Configuration registry

Status: Approved with its part (ADR-0074) (format: [README](README.md))
Part: [27](../spec/27-configuration-registry.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-27-001 | Every operational setting is registered in the Configuration registry table with its owner part, default, allowed range, unit, change authority, and restart behavior. | Configuration registry | Test case 1. | Two parts claim ownership of the same setting, expect review and R14 to fail. | none yet |
| REQ-27-002 | The `settings` module validates every setting against its allowed range on startup and fails fast with a typed configuration error on an out-of-range value. | Rules | Test cases 1 and 2. | `reliability.degradation.thresholds_pct` supplied out of ascending order, expect startup validation to fail. | none yet |
| REQ-27-003 | Cross-field invariants (`lease.heartbeat_seconds < lease.duration_seconds / 2`, `pagination.default_size <= pagination.max_size`, and the part 34 `resources.*` proof) are enforced on startup. | Configuration registry | Test cases 3 and 4. | `pagination.default_size` raised above `pagination.max_size` at runtime, expect rejection. | none yet |
| REQ-27-004 | Change authority (`Owner (ADR)`, `Owner`, `Operator`) and restart behavior (`Restart: Yes` vs `Restart: No`) are enforced on every configuration update, with an audit event on dynamic updates. | Rules | Test cases 5, 6 and 7. | An environment variable conflicts with a database setting, expect precedence rule and startup warning. | none yet |
| REQ-27-005 | Every constraint, budget, schema, state machine, and error code has exactly one owner in the SSOT owner table; citing parts reference the owner without restating values. | Single source of truth owner table | Test case 10. | A deprecated setting key remains in the environment file for one release, expect startup warning. | none yet |
| REQ-27-006 | Readiness rule R14 is specified to fail commits that restate a setting value outside its owner part or introduce an unregistered setting, while exempting code blocks, test fixtures, part 27's registry table, and historical ADRs. | Readiness rule R14 specification | Test cases 8, 9 and 10. | A test case passes an out-of-range value in a prose example, expect R14 exemption to allow it. | none yet |
