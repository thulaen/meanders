# ADR-0010: Apache AGE for the knowledge graph

Status: Accepted
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

The brief offered Postgres tables with JGraphT or Apache AGE (open question 11). The agent recommendation was tables with JGraphT.

## Decision

The owner chose Apache AGE. JGraphT stays available for in-memory algorithms.

## Alternatives considered

Postgres tables with JGraphT: no extension risk and no extra RAM. This was the agent recommendation. The owner chose differently.

## Consequences

Risks to specify and test: AGE must support the chosen Postgres version before that version is adopted; row-level security on graph data needs a verified approach; AGE migrations must fit the Flyway and one-schema-per-module rules. If a risk cannot be closed, a new ADR must supersede this one.
