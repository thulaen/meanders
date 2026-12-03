# Family L28: evidence, burden and statutory structure (law)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

This law-inspired family models structured forum guides, troubleshooting
claims, and cross-referenced sections using legal argumentation theory and
statutory network analysis. It applies *lex specialis* (specific answers beat
broad general threads), checks whether a linked target meets the required
burden of proof for a factual claim, enforces argument acceptability and
defeasible counter-evidence guards, and respects hierarchical statutory-style
cross-referencing across forum handbooks.

All ten methods are paper-inspired from primary peer-reviewed AI-and-law and
argumentation literature and implemented clean-room in Java using JGraphT,
CoreNLP dependency structures (ADR-0092), and C2 claim graphs. Under the
two-speed execution architecture (ADR-0091, Part 34), statutory hierarchy
trees, argumentation attack/support graphs, and corroboration tables
pre-compute during the nightly `Heavy-JVM` window into PostgreSQL and Caffeine
lookup tables; daytime candidate scoring reads those tables in parallel via
`StructuredTaskScope` inside the live latency budget (`< 2s` p95).

## Weight balance (ADR-0017, ADR-0091)

Every method in L28 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be set
to zero or switched off by an agent or meta-algorithm (only the owner may
disable a method for safety via M1.10).

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L28.1 | Lex-specialis specific-over-general routing | Paper-inspired (Prakken & Sartor 1996) | 0.12 | 0.04 | 0.22 | 0.26 |
| L28.2 | Burden-of-proof claim-evidence matching | Paper-inspired (Gordon et al. 2007) | 0.12 | 0.04 | 0.22 | 0.26 |
| L28.3 | Grounded argumentation acceptability check | Paper-inspired (Dung 1995) | 0.11 | 0.04 | 0.20 | 0.24 |
| L28.4 | Statutory hierarchy cross-reference depth | Paper-inspired (Bommarito & Katz 2010) | 0.11 | 0.04 | 0.20 | 0.24 |
| L28.5 | Statutory structural-complexity budget | Paper-inspired (Katz & Bommarito 2014) | 0.10 | 0.03 | 0.18 | 0.22 |
| L28.6 | Value-based audience-priority alignment | Paper-inspired (Bench-Capon 2003) | 0.10 | 0.03 | 0.18 | 0.22 |
| L28.7 | Defeasible rebutting-counterexample guard | Paper-inspired (Pollock 1987) | 0.09 | 0.03 | 0.17 | 0.21 |
| L28.8 | Dialectical support-chain verification | Paper-inspired (Verheij 2003) | 0.09 | 0.03 | 0.17 | 0.21 |
| L28.9 | Toulmin claim-warrant-backing alignment | Paper-inspired (Toulmin 1958/2003) | 0.08 | 0.03 | 0.16 | 0.20 |
| L28.10 | Critical-question argumentation completeness | Paper-inspired (Walton et al. 2008) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L28.1 Lex-specialis specific-over-general routing

* **Origin:** paper-inspired (Prakken & Sartor 1996).
* **What it does:** Compares candidate targets covering the same topic
  hierarchy and prefers the narrowest specific guide whose scope exactly
  matches the source sentence's entity and qualifiers over a broad catch-all
  mega-thread (*lex specialis derogat legi generali*).
* **Sources:** Henry Prakken and Giovanni Sartor, *A Dialectical Model of
  Assessing Conflicting Arguments in Legal Reasoning*, Artificial Intelligence
  and Law 4(3-4), 1996, pages 331 to 368, DOI 10.1007/BF00118496.
* **Clean-room note:** Uses the published specificity-precedence rule over
  hierarchically ordered topic rules, implemented independently in Java using
  C3 entity specificity and C4 subtopic depth.
* **Settings:** `l28.lexspec.specificity_bonus` (default 0.35, limits 0.10 to
  0.80), `l28.lexspec.min_entity_match` (default 0.60, limits 0.30 to 0.90).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Sends
  readers straight to the exact specific answer instead of generic hubs.
* **Tests:** a narrow thread matching both device model and error code
  outscores a broad category overview thread.
* **Verified:** 2026-12-03.

### L28.2 Burden-of-proof claim-evidence matching

* **Origin:** paper-inspired (Gordon, Prakken & Walton 2007).
* **What it does:** Checks the evidentiary standard required by the source
  claim (casual opinion vs. technical measurement vs. YMYL safety/money/law
  claim from C17) and scores candidate destinations higher when they supply
  explicit data, measurements, or primary-source backing meeting that burden.
* **Sources:** Thomas F. Gordon, Henry Prakken, and Douglas Walton, *The
  Carneades model of argument and burden of proof*, Artificial Intelligence
  171(10-15), 2007, pages 875 to 896, DOI 10.1016/j.artint.2007.04.010.
* **Clean-room note:** Uses the published tiered proof-standard concept
  (scintilla, preponderance, clear-and-convincing), implemented independently
  in Java over C2 extracted claims and C8/C17 primary-evidence indicators.
* **Settings:** `l28.burden.ymyl_min_evidence` (default 0.80, limits 0.60 to
  0.95), `l28.burden.general_min_evidence` (default 0.35, limits 0.15 to 0.60).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Ensures
  strong claims link only to well-evidenced destination guides.
* **Tests:** for a safety-sensitive claim, a thread with cited measurements
  outscores an unsupported anecdote thread.
* **Verified:** 2026-12-03.

### L28.3 Grounded argumentation acceptability check

* **Origin:** paper-inspired (Dung 1995).
* **What it does:** Builds a lightweight directed attack/rebuttal graph across
  conflicting forum answers inside the same topic cluster during `Heavy-JVM`
  and boosts candidates belonging to the grounded (undefeated, defended)
  consensus extension while penalizing unrefuted-attack targets.
* **Sources:** Phan Minh Dung, *On the acceptability of arguments and its
  fundamental role in nonmonotonic reasoning, logic programming and n-person
  games*, Artificial Intelligence 77(2), 1995, pages 321 to 357, DOI
  10.1016/0004-3702(94)00041-X.
* **Clean-room note:** Uses the published grounded-extension fixed-point
  semantics over abstract attack graphs, written independently in Java over
  C2 claim-contradiction edges.
* **Settings:** `l28.dung.max_attack_depth` (default 4, limits 2 to 8),
  `l28.dung.defeated_penalty` (default 0.50, limits 0.20 to 0.90).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Keeps
  links pointing to community-defended answers rather than debunked claims.
* **Tests:** an answer debunked by a defended counter-thread falls outside the
  grounded extension and scores lower than the defended consensus answer.
* **Verified:** 2026-12-03.

### L28.4 Statutory hierarchy cross-reference depth

* **Origin:** paper-inspired (Bommarito & Katz 2010).
* **What it does:** Maps the forum's category, sub-forum, sticky handbook, and
  FAQ tree like a hierarchical statutory code, rewarding clean cross-references
  between sister sections or parent definitions while penalizing circular
  definition loops.
* **Sources:** Michael J. Bommarito II and Daniel Martin Katz, *A mathematical
  approach to the study of the United States Code*, Physica A 389(19), 2010,
  pages 4195 to 4200, DOI 10.1016/j.physa.2010.05.057.
* **Clean-room note:** Uses the published tree-plus-cross-reference structural
  modeling of hierarchical codes, implemented independently in Java over
  XenForo node hierarchies and C20 heading outlines.
* **Settings:** `l28.statute.tree_depth_weight` (default 0.30, limits 0.10 to
  0.70), `l28.statute.circular_def_penalty` (default 0.60, limits 0.20 to 0.95).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Builds
  clean, navigable cross-references across structured reference sections.
* **Tests:** linking a specialized sub-guide to a foundational glossary thread
  scores higher than creating a 2-node mutual definition cycle.
* **Verified:** 2026-12-03.

### L28.5 Statutory structural-complexity budget

* **Origin:** paper-inspired (Katz & Bommarito 2014).
* **What it does:** Measures the structural reading complexity (heading depth,
  conditional branching, and outbound cross-reference load) of source and
  destination pages, avoiding overwhelming already complex pages with dense
  chains of mandatory cross-references.
* **Sources:** Daniel Martin Katz and Michael J. Bommarito II, *Measuring the
  complexity of the law: the United States Code*, Artificial Intelligence and
  Law 22(4), 2014, pages 337 to 374, DOI 10.1007/s10506-014-9160-8.
* **Clean-room note:** Uses the published composite structural/interdependence
  complexity measure, computed independently in Java from C9 readability and
  outbound cross-reference counts.
* **Settings:** `l28.complex.max_ref_density` (default 0.04, limits 0.01 to
  0.10), `l28.complex.depth_norm` (default 4, limits 2 to 8).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Keeps
  reader cognitive load manageable when navigating linked guides.
* **Tests:** a clean self-contained destination outscores an equally relevant
  page that requires 12 chained cross-references to understand.
* **Verified:** 2026-12-03.

### L28.6 Value-based audience-priority alignment

* **Origin:** paper-inspired (Bench-Capon 2003).
* **What it does:** Aligns candidate selection with explicit reader-intent
  value hierarchies inferred by C5 (for example, safety > accuracy > speed for
  troubleshooting queries; clarity > completeness for beginner queries),
  resolving ties between valid destinations in favor of the active reader value.
* **Sources:** Trevor J. M. Bench-Capon, *Persuasion in Practical Argument
  Using Value-based Argumentation Frameworks*, Journal of Logic and Computation
  13(3), 2003, pages 429 to 448, DOI 10.1093/logcom/13.3.429.
* **Clean-room note:** Uses the published audience-ordered value preference
  over competing arguments, implemented independently in Java using C5 intent
  classes and C8/C11 quality sub-scores.
* **Settings:** `l28.vaf.value_margin` (default 0.20, limits 0.05 to 0.50),
  `l28.vaf.tie_break_scale` (default 1.0, limits 0.25 to 2.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Matches
  destination style to what the reader values most in that context.
* **Tests:** for a troubleshooting intent source, a verified safety-first
  diagnostic guide beats a quick-shortcut thread.
* **Verified:** 2026-12-03.

### L28.7 Defeasible rebutting-counterexample guard

* **Origin:** paper-inspired (Pollock 1987).
* **What it does:** Distinguishes rebutting defeaters (later posts showing a
  guide's conclusion is wrong) from undercutting defeaters (posts showing the
  guide applies only under older preconditions or hardware versions), lowering
  scores when source context violates a target's known applicability caveats.
* **Sources:** John L. Pollock, *Defeasible Reasoning*, Cognitive Science
  11(4), 1987, pages 481 to 518, DOI 10.1207/s15516709cog1104_4.
* **Clean-room note:** Uses the published rebutting versus undercutting
  defeater distinction, implemented independently in Java over CoreNLP
  conditional/negation dependency patterns and C12 version tags.
* **Settings:** `l28.defeasible.undercut_penalty` (default 0.35, limits 0.10
  to 0.80), `l28.defeasible.rebut_penalty` (default 0.70, limits 0.30 to 0.95).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Stops
  links from sending modern-version readers to legacy-only workarounds.
* **Tests:** a source asking about Version 2 receives a lower score for a
  target marked "applies to Version 1 only" than for an un-undercut guide.
* **Verified:** 2026-12-03.

### L28.8 Dialectical support-chain verification

* **Origin:** paper-inspired (Verheij 2003).
* **What it does:** Tracks positive dialectical support chains (claim ->
  linked evidence -> independent corroborating thread) and awards extra credit
  when a candidate destination is corroborated by at least two independent
  forum authors or primary references.
* **Sources:** Bart Verheij, *DefLog: on the Logical Interpretation of Prima
  Facie Justified Assumptions*, Journal of Logic and Computation 13(3), 2003,
  pages 319 to 346, DOI 10.1093/logcom/13.3.319.
* **Clean-room note:** Uses the published dialectical justification-chain
  concept, computed independently in Java from distinct author IDs and C2
  claim corroboration edges.
* **Settings:** `l28.deflog.min_corroborators` (default 2, limits 2 to 6),
  `l28.deflog.chain_decay` (default 0.75, limits 0.40 to 0.95).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Rewards
  well-corroborated community answers over lone unverified posts.
* **Tests:** an answer corroborated by 3 independent authors outscores a
  single-author unverified reply with identical text length.
* **Verified:** 2026-12-03.

### L28.9 Toulmin claim-warrant-backing alignment

* **Origin:** paper-inspired (Toulmin 1958/2003).
* **What it does:** Identifies sentences in the source post that assert a claim
  lacking local backing and pairs them with candidate destinations that provide
  the explicit warrant, data, or step-by-step backing for that exact claim.
* **Sources:** Stephen E. Toulmin, *The Uses of Argument* (updated edition),
  Cambridge University Press, 2003 (first published 1958), DOI
  10.1017/CBO9780511840005.
* **Clean-room note:** Uses the published claim-data-warrant-backing role
  structure, implemented independently in Java using CoreNLP clause roles and
  C2 claim-evidence pairing.
* **Settings:** `l28.toulmin.backing_boost` (default 0.30, limits 0.10 to
  0.70), `l28.toulmin.qualifier_match_min` (default 0.50, limits 0.20 to 0.85).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Places
  internal links right where readers naturally ask "why?" or "show me proof".
* **Tests:** linking an asserted claim to a destination containing supporting
  evidence data outscores linking it to another bare claim.
* **Verified:** 2026-12-03.

### L28.10 Critical-question argumentation completeness

* **Origin:** paper-inspired (Walton, Reed & Macagno 2008).
* **What it does:** Evaluates candidate destinations against the standard
  critical questions for their topic type (prerequisites, edge cases, failure
  modes, and alternatives), boosting thorough guides that anticipate reader
  follow-up questions.
* **Sources:** Douglas Walton, Chris Reed, and Fabrizio Macagno,
  *Argumentation Schemes*, Cambridge University Press, 2008, DOI
  10.1017/CBO9780511802034.
* **Clean-room note:** Uses the published critical-question completeness
  checklist concept for practical reasoning schemes, implemented independently
  in Java over C15 Q&A coverage and C8 completeness signals.
* **Settings:** `l28.walton.min_cq_coverage` (default 0.50, limits 0.20 to
  0.85), `l28.walton.scheme_weight` (default 0.25, limits 0.05 to 0.60).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Favors
  complete, thoughtful guides that answer the reader's next question too.
* **Tests:** a troubleshooting guide covering prerequisites, steps, and common
  failure modes outscores a one-liner tip lacking caveats.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l28.<number>` (for example
  `methods.l28.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, live lookup latency (p50 and p95),
  `Heavy-JVM` pre-compute duration, grounded-extension coverage ratio, cache
  hit ratio, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
