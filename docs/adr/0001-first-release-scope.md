# ADR-0001: First release scope and phase order

Status: Accepted (memory cap superseded in part by ADR-0034, 13 GB; Release 1 700-method scope amended by ADR-0091)
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

The brief left the first release scope open (open question 1). Everything must run on the Dell inside the 12 GB cap.

## Decision

Build in three phases. Release 1 is Phase 1 only. Phase 1 (foundation and insight): settings, storage, XenForo and Google ingestion, embeddings and search, the ledger, the MCP toolkit, dashboard basics and the quality gates. Phase 2: internal-link suggestions and the XenForo add-on. Phase 3: ranking, the autotuner and the methods engines.

## Alternatives considered

Link suggestions first: foundations built under time pressure. Ledger and plugin switch-over only: no new capability for a long time.

## Consequences

The GA4 custom event and the link tagging convention are defined in Phase 1, so the Phase 2 add-on tags every link it places from its first release and GA4 history starts with the first placed link. The ranking gates in ADR-0003 (nDCG@10 and Precision@6 against a champion) do not apply to release 1, because no ranking model exists until Phase 3. The performance and security gates in ADR-0002 apply to every release. The plugin's ledger and duplicate checks leave the Claude Sheet first. Link suggestions wait for Phase 2.
