# Traceability: part 25, Module topology and drift control

Status: Approved with its part (ADR-0074, ADR-0075, ADR-0081) (format: [README](README.md))
Part: [25](../spec/25-module-topology-and-drift-control.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-25-001 | The base package is `org.meanders`. Each of the 24 modules and the kernel is a direct sub-package. | Base package and layout | A class in a top-level package outside `org.meanders`, expect the layout check to fail (derived). | A module with no `package-info.java`, expect `verify()` and the table test to fail. | none yet |
| REQ-25-002 | Only the `api` and `events` packages of a module are named interfaces. All other packages are private. | Base package and layout | Test case 3: a class from `ledger.internal` used in `ranking`, expect the build to fail. | A needed type that is not in `api`, expect it to move to `api` through a change to the owning part. | none yet |
| REQ-25-003 | The module map has no cycle. Each module lists its allowed dependencies in the table. | Layers and module map | Compute the graph from the table, expect no cycle (derived). | Two modules that need each other, expect one to use an event. | none yet |
| REQ-25-004 | `ApplicationModules.verify()` passes, and each `allowedDependencies` list equals its table row. | Drift checks | Test cases 1 and 2. | A dependency added in code and not in the table, expect failure. | none yet |
| REQ-25-005 | A class outside `api` and `events` is not used by another module. | Drift checks | Test case 3. | A reflection lookup of a foreign internal class, expect the ArchUnit rule to flag the class name literal (derived). | none yet |
| REQ-25-006 | The kernel holds only validated immutable records and closed result types, with no Spring, input or output, clock or logic. | Shared kernel | Test case 4. | A kernel record needs a new field, expect an optional field with a version. | none yet |
| REQ-25-007 | A module reads only its own schema. Foreign data comes through an `api` facade or an event. Each module has its own database role and Flyway location. | Data ownership | Test case 7. | A query that joins a foreign schema, expect the database role to refuse it (derived). | none yet |
| REQ-25-008 | Every event goes through the publication registry in the same transaction as the state change. | Events | Test case 8. | A rollback after publish, expect no publication. | none yet |
| REQ-25-009 | The registry's automatic republish on restart is off. One job in the app resubmits incomplete publications after `events.resubmit_after_seconds` (60). | Events | Test case 9. | App and worker start together, expect only the app resubmits. | none yet |
| REQ-25-010 | Only an event marked `@Externalized` in a module's `events` package is relayed to Kafka, keyed by aggregate id, and it has a schema in `contracts/events/`. | Events | Test case 10. | A consumer relies on order across aggregates, expect the design to reject it (derived). | none yet |
| REQ-25-011 | A publication that exhausts its retries is failed, raises an incident and is resubmitted only by an MCP tool call with a reason. | Events | Test case 11. | An unknown `schemaVersion`, expect a typed rejection to the dead letter (ADR-0077). | none yet |
| REQ-25-012 | Beans use constructor injection only. Field and setter injection are banned, and circular references are off. | Wiring rules | Test case 5. | A circular bean pair, expect startup to fail (derived). | none yet |
| REQ-25-013 | Time comes only from an injected `Clock`. Random values come only from a seeded source. Direct calls are banned outside tests. | Wiring rules | Test case 6. | A test that needs the time, expect it to inject a fixed `Clock`. | none yet |
| REQ-25-014 | The module diagrams and canvases from `Documenter` are committed, and a fresh run must match them. | Drift checks | Test case 12. | A module change with no regenerated files, expect the check to fail. | none yet |
| REQ-25-015 | Start-up follows the layer order. A module is ready only after its migration and health checks pass. Shutdown is graceful within `lifecycle.shutdown_timeout_seconds` (30). | Wiring rules | Start the stack, expect layer 0 to 6 order in the log (derived). | A worker stopped mid-item, expect a checkpoint or completion (part 22). | none yet |
| REQ-25-016 | The settings `events.completed_retention_days` (30), `events.resubmit_after_seconds` (60) and `lifecycle.shutdown_timeout_seconds` (30) are owned here. Their ranges are in part 27. | Events | A value outside its range, expect startup to fail (derived). | A janitor run while a publication is incomplete, expect it to keep it. | none yet |
| REQ-25-017 | Each module starts alone with its listed dependencies in an `@ApplicationModuleTest`, and migrations on a fresh database succeed in layer order. | Drift checks | Start each module alone (derived). Run all migrations on an empty database (derived). | A module that needs an undeclared bean, expect its test to fail. | none yet |
