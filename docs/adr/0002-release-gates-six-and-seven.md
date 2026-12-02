# ADR-0002: Release gates six and seven

Status: Accepted (memory cap superseded in part by ADR-0034, 13 GB)
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

The brief fixed five release gates and left two open (open question 2).

## Decision

Gate 6 is performance: no p50 or p95 regression beyond the set limits, and the 12 GB RAM cap holds. Gate 7 is security: no known vulnerabilities above the set severity, an SBOM exists, and signed provenance verifies.

## Alternatives considered

Backup and restore plus accessibility, or performance plus backup and restore. Those checks stay in tier 4 but are not named gates.

## Consequences

Backup and restore, upgrade path and accessibility audits stay as tier 4 checks but are not named gates.
