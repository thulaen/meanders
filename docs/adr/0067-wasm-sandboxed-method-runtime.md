# ADR-0067: WASM sandboxed method runtime in Wasmtime

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 3 (`docs/spec/03-architecture.md`) previously rejected runtime plugin
loading in *Alternatives considered* because arbitrary JVM classloading or
native dynamic libraries share process memory, can bypass Spring Modulith
boundaries, and can crash or compromise the core application. WebAssembly
(WASM) executed inside **Wasmtime** changes this tradeoff fundamentally:
linear memory is hardware-isolated, execution is deterministically bounded by
instruction fuel, I/O is denied by default (WASI capability-based security),
and bundles are cryptographically signed before loading.

## Decision

Add a **WASM sandboxed method runtime in Wasmtime** amending part 3
(`docs/spec/03-architecture.md`, explicitly superseding its rejected runtime-
loading alternative for community/third-party methods) and part 7
(`docs/spec/07-methods-framework.md`), tracked in
`docs/traceability/03-architecture.md` (`REQ-03-067` and `REQ-03-068`):

1. **Owning module and lane:** Owned by `methods` (no new module). Wasmtime
   executes inside an **isolated ephemeral/sidecar worker process** (never
   loading native Rust/C JNI directly into the core Spring Boot web JVM,
   preserving part 3 process isolation and ADR-0021). Runs in the **overnight**
   batch lane (or bounded online scoring lane when explicitly enabled).
2. **Memory estimate (ADR-0034):** Peak Wasmtime worker budget <= 256 MB
   (per-module linear memory cap `methods.wasm.max_memory_mb`, default `32` MB;
   within the 13 GB host cap; zero core-JVM native memory).
3. **Sandbox security contract:**
   - *Fuel limits:* Every invocation receives a deterministic instruction fuel
     cap (`methods.wasm.max_fuel`, default `10_000_000`); fuel exhaustion traps
     cleanly and returns a bounded timeout error.
   - *Zero I/O by default:* WASI filesystem, network, clock, and environment
     capabilities are denied by default; any capability grant must be declared
     explicitly in the bundle manifest and approved by the policy engine.
   - *Cryptographic signing (ADR-0035):* Every `.wasm` method bundle must be
     signed with the pipeline release signing key (from encrypted settings) and
     verified before instantiation; unsigned or tampered bundles are rejected.
4. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `methods.wasm_runtime` (ADR-0028, off by default); once shipped, the
   permanent kill switch lives in dashboard M1.10 (ADR-0028). Disabling it
   reverts immediately to built-in Java 25 methods; previous signed `.wasm`
   bundles remain versioned for instant rollback.
5. **Evaluation evidence plan:** Verified by security escape tests (memory OOB,
   infinite-loop fuel trap, unauthorized WASI syscall rejection, tampered
   signature rejection) plus golden method parity tests.
6. **Data stored and retention:** Signed `.wasm` bundles, capability manifests,
   and fuel/trap telemetry stored in `/srv/data` and PostgreSQL `methods`
   schema, retaining the latest 5 signed versions per method (telemetry 90
   days).
7. **Licence check (ADR-0021):** **Wasmtime** is licensed under **Apache-2.0
   with LLVM Exception** (Bytecode Alliance; compatible with GPL-3.0-or-later
   per ADR-0019/ADR-0021), verified from primary sources before first use.

## Alternatives considered

* **JVM `URLClassLoader` / OSGi runtime plugins:** Rejected by part 3; shares
  JVM heap and cannot enforce deterministic CPU fuel or capability-level I/O
  isolation.
* **Spawning a full Docker container per community method:** Excessive memory
  overhead under the 13 GB cap (ADR-0034).

## Consequences

* Safely enables community and synthesized methods with deterministic fuel
  bounds, capability-based zero-I/O isolation, and cryptographic signing.
* Amends `docs/spec/03-architecture.md` (explicitly superseding its rejected
  runtime-loading alternative for sandboxed WASM methods),
  `docs/spec/07-methods-framework.md`, and
  `docs/traceability/03-architecture.md`.
* Open question: Should the default per-invocation fuel cap be `10_000_000`
  instructions and per-module linear memory cap be `32` MB
  (`methods.wasm.max_fuel = 10_000_000`, `methods.wasm.max_memory_mb = 32`)
  (proposed: yes; owner to confirm on ADR acceptance)?
