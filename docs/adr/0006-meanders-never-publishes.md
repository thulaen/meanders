# ADR-0006: Meanders never publishes articles

Status: Accepted
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

The brief asked whether articles are published manually or through the XenForo API (open question 6).

## Decision

Meanders never publishes. The owner pastes articles into XenForo. Meanders finds new threads through its normal sync, indexes them and suggests internal links. The add-on may change forum posts only by placing accepted links. It also stores suggestions, decisions and edit records in its own tables.

## Alternatives considered

Manual first with approved API publishing later. API publishing with approval from the start. Both need write access beyond link placement.

## Consequences

Gap 5 (publishing path) is resolved. The add-on's permission surface stays small and easier to threat-model.
