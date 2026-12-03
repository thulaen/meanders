# ADR-0021: Library licences and versions checked on 2026-12-02

Status: Accepted (amended in part by ADR-0092 and ADR-0093 — Stanford CoreNLP GPLv3, Qwen BPE tokenizer, and AGPL-3.0 Loki/Tempo/Pyroscope containers)
Date: 2026-12-02
Decided by: Owner (thulaen) asked for the check. An agent did it.

## Context

Part 21 names libraries for the search-model. The owner asked to verify each
one from primary sources before first use. An agent read each project's
licence and release information from GitHub on 2026-12-02.

## Decision

Use these libraries with these licences. Versions are the latest releases the
agent saw and are not pinned yet.

| Library | Licence | Latest release seen | Note |
|---|---|---|---|
| Smile | Core libraries: GPLv3 or commercial. `serve`: AGPLv3 or commercial. `studio`: Business Source License 1.1 or commercial | 7.3.0 (2026-11-16) | Use only the core libraries (`base`, `core`, `nlp`, `plot` and related). Never use `serve` or `studio`. |
| LightGBM Java binding (lightgbm4j) | MIT | 4.7.0-2 (2026-10-06) | Wraps native code, so run it in an isolated process (gap 32). |
| Tablesaw | Apache-2.0 | 0.44.4 (2026-01-09) | |
| Hipparchus | Apache-2.0 | 5.0 (2026-11-28) | |
| XGBoost (XGBoost4J) | Apache-2.0 | 3.4.2 (2026-09-15) | Wraps native code, same isolation. |
| Tribuo | Apache-2.0 | 4.3.2 (2025-04-04) | The last release is 20 months old. Check maintenance before depending on it. |
| JGraphT | EPL-2.0 and LGPL (two licence files) | not read | Pick the LGPL option and confirm compatibility with GPL-3.0-or-later in the tier 4 licence scan. |
| ONNX Runtime | Not verified | not read | The API lookup failed. Verify from its primary source before first use. |

## Alternatives considered

* Using Apache Commons Math instead of Smile (permissive licence). The owner
  chose Smile (ADR-0018).
* Skipping the check until the build starts. The owner asked for it now.

## Consequences

* **Smile and the GPL.** Meanders is GPL-3.0-or-later (ADR-0019). Smile's
  core is GPLv3, which a GPL-3.0-or-later project can use. The commercial
  licence matters only if Meanders is ever distributed without GPL terms.
* **Not checked:** each library's support for Java SE 25 (ADR-0022) and native-library
  needs, and ONNX Runtime's licence. These stay tasks in part 21.
* The licence scan in tier 4 must re-check the pinned versions.
