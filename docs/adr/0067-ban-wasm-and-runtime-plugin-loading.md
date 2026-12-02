# ADR-0067: Ban WebAssembly (WASM) and preserve compile-time method loading

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), confirmed on 2026-12-02.

## Context

A proposed draft for ADR-0067 suggested adding a WebAssembly (WASM) sandboxed
method runtime in Wasmtime to load community/third-party methods at runtime.
The owner rejected WASM on 2026-12-02 and directed that WebAssembly be banned
across Meanders, preserving part 3's decision to keep all methods compiled and
verified at build time.

## Decision

1. **Ban WebAssembly (WASM):** WebAssembly, Wasmtime, and any WASM runtime or
   `.wasm` execution engine are permanently forbidden in Meanders.
2. **Preserve compile-time method loading:** All methods (including synthesized
   methods under ADR-0059) are implemented in Java 25, compiled at build time,
   and verified through the full Tier 2/3 quality gates (ADR-0032, ADR-0049,
   ADR-0050). Part 3's rejection of runtime plugin loading stands unchanged.

## Alternatives considered

* **Wasmtime sandboxed runtime:** Rejected by owner on 2026-12-02; adds an
  unwanted runtime surface and build/signing complexity for a single-owner
  self-hosted engine.

## Consequences

* Keeps the runtime stack simpler, smaller under the 13 GB cap (ADR-0034), and
  fully verifiable by Java 25 static analysis, ArchUnit, and PITest.
* Updates `docs/spec/03-architecture.md` and
  `docs/traceability/03-architecture.md` (`REQ-03-067`). Open questions: none.
