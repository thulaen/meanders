# ADR-0017: Method catalog approval, balance rules and research rules

Status: Accepted (amended in part by ADR-0091 — 700-method catalog and bounded M2–M4/M6–M20 weights)
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

The owner reviewed the family list in
[Appendix A](../spec/appendix-a-patent-research.md) and answered its open
questions.

## Decision

1. **Origins.** A method has one of three origins: patent-inspired,
   paper-inspired or owner-designed. This changes the brief's "every method
   is patent-inspired".
2. **Family list.** The 20 content families, 20 internal-linking families and
   50 meta-algorithms are approved with these amendments: M1.1 (floor,
   ceiling and share cap on every method weight), M1.10 (owner safety switch
   only), M3.10 (model features only, never methods), M4.1 and M4.2 (minimum
   share for every option), M5.10 (balance monitor that only reports) and
   C19 (page states are not method retirement).
3. **Layers.** The five meta-algorithm layers and their order of authority
   are approved.
4. **Research order and batch size.** The proposed research order is approved.
   Each commit covers one family (10 methods) and runs all nine reviews.
5. **Methods are never off, zero or too high.**
   * No agent and no meta-algorithm can switch a method off or retire it.
     Only the owner can, through the dashboard, and only for safety. The
     owner keeps the final say.
   * Feature flags only hide methods that are not built yet.
   * Every method has a researched starting weight. The autotuner can move a
     weight only inside a floor and a ceiling around that default, and no
     method may exceed a set share of the total. The band and the share are
     settings with limits, found during research. Methods must stay balanced,
     and the autotuner acts accordingly.
   * Every configuration in the allocation layer keeps a minimum share of
     placements, so none is starved. The share is a setting.
6. **Legal note.** The catalog states that it is not a legal opinion and
   suggests legal advice before any commercial use. Every method must still
   be implemented by clean-room implementation.
7. **Core update dates.** Meanders reads them from the Google Search Status
   incidents feed (see [ADR-0018](0018-search-model-module.md)). Manual entry
   in the dashboard stays as a fallback.
8. **Patent research.** The owner asked to start adding patent-derived
   features and the patent research. Research follows the approved order and
   process, one family per commit.

## Alternatives considered

* A kill switch and retirement proposals usable by the tuner (the draft list).
  Rejected: the owner wants every method always active and balanced.
* A fixed share per family (strictly balanced, little room to learn) and a
  floor-only rule (no upper limit). Rejected in favor of a floor and ceiling
  around a researched default.
* Letting losing configurations decay toward zero. Rejected.

## Consequences

* The draft meta-algorithms M1.10 (kill switch) and M5.10 (retirement
  proposal) change. Appendix A is amended in the same commit.
* Research must produce, for every method, a starting weight, a floor and a
  ceiling, with reasons.
* The brief's per-method feature flag (gap 69) keeps its meaning only for
  unfinished methods.
