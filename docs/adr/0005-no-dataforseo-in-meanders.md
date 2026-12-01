# ADR-0005: Meanders does not use DataForSEO

Status: Accepted
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

The brief listed DataForSEO ownership as open (open question 5) and included spending caps (gap 54) and ownership (gap 20).

## Decision

Meanders never calls DataForSEO. It uses only Search Console, GA4, the XenForo API and its own data. DataForSEO stays with the seo-cluster-writer plugin. Gaps 20 and 54 are withdrawn; their numbers stay, marked withdrawn.

## Alternatives considered

Both Meanders and the plugin call DataForSEO with a shared budget. The plugin keeps ownership and hands data to Meanders. The owner chose neither.

## Consequences

Ported plugin logic works in its Search Console fallback mode, with no volume or keyword difficulty. The specification must not depend on those figures.
