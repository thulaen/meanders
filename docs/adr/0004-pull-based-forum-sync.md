# ADR-0004: Pull-based forum sync

Status: Accepted
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

The forum server is outside the home network (open question 4). An inbound path to the Dell is an attack surface.

## Decision

Meanders polls the XenForo REST API on a schedule using change timestamps, with a catch-up sync. No inbound port is opened. Webhooks are optional and only if a safe relay is later approved by a new ADR.

## Alternatives considered

An outbound tunnel from the Dell (third-party dependency, internet-facing path). A relay on the forum host (more to run on the forum server).

## Consequences

Events arrive with a delay of minutes, which suits indexing and link suggestions.
