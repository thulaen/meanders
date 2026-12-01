# ADR-0008: Use mcp-remote for the Windows bridge, dedicated bridge later

Status: Accepted
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

The Claude desktop app on Windows needs a bridge to the Dell's MCP endpoint (open question 9).

## Decision

Start with the ready-made mcp-remote bridge, which needs Node.js on Windows. Build a small signed bridge only if mcp-remote proves unreliable.

## Alternatives considered

A dedicated small bridge from the start (more to build and sign). Claude Code only (the plugin could not use Meanders).

## Consequences

Less to build and sign in release 1. Gap 38 (signing the bridge) applies only if a dedicated bridge is built.
