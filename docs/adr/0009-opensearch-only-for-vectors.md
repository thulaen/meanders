# ADR-0009: OpenSearch is the only vector store

Status: Accepted
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

The brief asked whether to keep pgvector beside OpenSearch (open question 10).

## Decision

Vectors live in OpenSearch only. Postgres is the system of record for everything else and does not hold vectors. Revisit only if a measured need appears.

## Alternatives considered

Both pgvector and OpenSearch (RAM and sync cost). pgvector only (OpenSearch is still needed for keyword search and logs).

## Consequences

Saves RAM and avoids syncing two stores. The topology line that mentions pgvector is superseded.
