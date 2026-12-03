# Traceability: part 33, Build order and maintenance

Status: Approved with its part (ADR-0021, ADR-0022, ADR-0035, ADR-0074) (format: [README](README.md))
Part: [33](../spec/33-build-order-and-maintenance.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-33-001 | Implementation follows build stages B0, B0.5 (pipeline & host hardening: locked Dell toolchain, Corretto 25 / Dagger rootless-sandbox / `resources.cap_gb` build spikes, Tier 3 Dagger CI with R13/R14, and GitHub path protection on hooks/skills/`lefthook.yml`), and B1 through B5 in layer order (part 25, ADR-0089), and no stage begins until the prior stage exit gate passes at 100 percent (ADR-0032). | Build stages and exit gates | Test case 1. | An open P1 issue or incomplete B0.5 deliverable (missing Corretto 25 / Node 24 LTS / Dagger toolchain, unrecorded spike, disabled Tier 3 CI, or unprotected hook paths) remains at a stage boundary, expect the exit gate to block the next stage. | none yet |
| REQ-33-002 | Stack versions (Java 25 Corretto, Spring Boot 4.2.0, Spring Modulith 2.x, PostgreSQL 19, and pinned supporting containers) are locked in build files and require owner approval for bumps (ADR-0021, ADR-0069). | Authoritative stack version table | Test case 2. | Critical CVE requires out-of-band security patch, expect expedited owner approval and full Tier 1–3 gate run. | none yet |
| REQ-33-003 | Build stage B1 executes the walking-skeleton measurement plan proving the unmeasured numbers of parts 25, 26, and 34 before B2 begins. | Walking-skeleton measurement plan | Test case 3. | Measured service memory exceeds part 34 initial limit, expect part 34 proof updated and approved before B2. | none yet |
| REQ-33-004 | Maintenance activities follow the weekly, monthly, quarterly, and on-demand/scheduled calendar (including Ed25519 key rotation, Runbook 10), and agents remind the owner in chat whenever a scan, gate run, restore drill, or waiver is overdue (part 23). | Maintenance calendar | Test case 4. | Quarterly restore drill exceeds 90 days, expect overdue reminder surfaced in chat. | none yet |
