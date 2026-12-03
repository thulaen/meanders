---
name: maintainability-review
description: Use before every commit to main to review code and docs for long-term maintainability, readability, scalability, easy rollback, and all 14 clean-code principles (ADR-0095).
---

# Maintainability review

Run this review on the staged change before every commit to main, including
documentation commits. Read the whole staged diff first (`git diff --cached`).
Judge the change only against what it contains and the specification in
`docs/`. Don't edit files during a review. Report findings only.

## Checklist

Code and specifications are read far more often than written. Optimize for the
reader and verify all 14 clean-code principles plus readability, scalability,
and rollback (ADR-0095):

### The 14 clean-code principles

1. **Clarity over cleverness.** Prefer the simplest solution that works. Avoid
   obscure tricks, deep nesting, and cryptic one-liners.
2. **Small, focused units.** Functions, classes, and sections do one clear job
   at a single level of abstraction (describable without "and").
3. **Meaningful names.** Identifiers, filenames, and headings reveal intent and
   follow repository naming conventions consistently.
4. **Separation of concerns.** Keep business logic, data access, presentation,
   and policy rules cleanly separated so changes do not cross boundaries.
5. **Loose coupling and high cohesion.** Depend on abstractions and public
   module APIs rather than internal details; keep related logic together.
6. **Judicious DRY without premature abstraction.** Factor genuinely shared
   behavior once without forcing leaky or premature abstractions.
7. **Explicit and honest error handling.** Fail fast, surface typed errors at
   the right boundary, and never swallow exceptions silently.
8. **Consistency with project conventions.** Follow existing formatting,
   structure, style, and idioms without introducing one-off patterns.
9. **Testability as a design signal.** Flag rigid dependencies, hidden globals,
   or tangled control flow that make focused testing hard.
10. **Immutable data and controlled state.** Prefer immutable values/records;
    avoid mutable globals, hidden shared state, and unnecessary side effects.
11. **Minimal dependencies and public surface area.** Keep module imports,
    third-party dependencies, and exported APIs as small as needed.
12. **Comments explain why, not what.** Code and clear names state what
    happens; comments record invariants, trade-offs, and constraints only.
13. **Continuous small refactors.** Leave touched code slightly cleaner in
    small, safe steps rather than letting debt compound.
14. **Avoiding premature optimization and abstraction.** Optimize measured
    bottlenecks and abstract proven patterns, not speculative guesses.

### Readability, scalability, and easy rollback

* **Easy to read and understand.** Clear flow, explicit contracts, and plain
  documentation referencing single-source-of-truth owners without duplication.
* **Easy to scale and extend.** New methods, modules, or settings plug in
  cleanly without modifying unrelated code or hardcoding enumerations.
* **Easy to roll back.** Schema, config, hook, and behavior changes are
  reversible (expand/contract, feature flags, version-aware checks) without
  breaking prior data or commits.

## What blocks

A finding is blocking when it states something false, contradicts the brief
or an accepted ADR, makes a common, plausible action fail, or introduces severe
coupling, unmaintainable complexity, or irreversible breakage without an ADR.
Report other findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW maintainability-review: PASS` when there are no blocking findings, or
`REVIEW maintainability-review: FAIL (<count> blocking)` otherwise.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record --skill maintainability` before
committing (ADR-0085, ADR-0095).

A review that did not read the whole diff must not report PASS.
