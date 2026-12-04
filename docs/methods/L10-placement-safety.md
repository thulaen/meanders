# Family L10: placement safety

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family enforces where internal links may and may not be placed, both in
new articles and in existing forum posts edited by the XenForo add-on.
In the linking engine these checks are rules in the business rules stage of
part 7, which runs after final ranking (L13), and they veto a candidate without
changing any score.

Following the approved research order (Appendix A steps 1 and 4), this file
holds all ten methods of family L10: six owner-designed safety rules
(L10.1 to L10.5 and L10.10) from the plugin and handoff brief:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (sections 2, 11, and 13);
* [ranking-craft.md](../../reference/plugin/skills/seo-cluster/references/ranking-craft.md)
  (section 8);
* [handoff-brief.md](../handoff-brief.md) (Autotuner and XenForo add-on
  sections);

plus four paper-inspired researched placement-safety guards (L10.6 to L10.9)
completing the family. All ten methods are hard safety rules, so no
composite score or weight applies (`Weight: none (rule)`).

## Related plugin rules owned by other families

These nearby rules belong to other families, so L10 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Anchor length, generic anchors, bolding, and document framing (`v3-prompt.md` section 6 item 8) | C9 (C9.6) |
| Canonical URL normalization (`autopilot.md` section 3) | C14 (C14.1) |
| Anchor uniqueness, style rotation, and target separation (`autopilot.md` section 11) | L9 |
| Link velocity limits (1 per run, 1 per 7 days, 4 per 30 days) (`autopilot.md` section 8) | L11 |
| Sibling-link mesh selection between published articles in one topic group (`autopilot.md` section 11) | L16 |
| Linked-page health check (`autopilot.md` section 11) | L17 |

## Rules the settings may not weaken

The plugin's rules and XenForo add-on safety rules are the owner's. Every
setting defaults to the owner's rule and may never be loosened.

## Adaptations for Meanders

* **Dual enforcement (drafts and XenForo add-on).** L10.1, L10.2, and L10.3
  check submitted drafts through the MCP tools (and mirror C9.6's mechanical
  counts). L10.1, L10.4, and L10.5 also run before every XenForo add-on
  suggestion is delivered and again inside the PHP add-on before writing
  BBCode.
* **Privacy (ADR-0019).** `{FORUM_ROOT}`, `{SITE_DOMAIN}`, and
  `{OTHER_OWNED_HOSTS}` come from settings, never from repository text.

## Methods

### L10.1 Link scope (`{FORUM_ROOT}` only)

* **Origin:** owner-designed (port of `autopilot.md` sections 2 and 11).
* **What it does:** Verifies that every internal link target starts with
  `{FORUM_ROOT}` after canonicalization (C14.1). Rejects any internal link
  pointing to `{SITE_DOMAIN}` outside `{FORUM_ROOT}`, `{OTHER_OWNED_HOSTS}`,
  or any other host. Any violation is a FAIL.
* **Source:** `autopilot.md` sections 2 and 11.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `links.forum_root` (populated from site settings, ADR-0019).
* **Weight:** none (rule).
* **Tests:** a link to `{FORUM_ROOT}threads/example.123/` passes. A link to
  `{SITE_DOMAIN}` outside `{FORUM_ROOT}` or to `{OTHER_OWNED_HOSTS}` fails.

### L10.2 Internal link count per article (1 or 2)

* **Origin:** owner-designed (port of `autopilot.md` sections 11 and 13).
* **What it does:** Enforces the per-article internal link count:
  * In daily mode: 1 or 2 internal links total — exactly 1 required
    linked-page link plus at most 1 optional sibling link to a `Published`
    article in the same topic group (real URL from the ledger, never a
    placeholder for an unpublished article).
  * In cluster-planning mode: exactly 1 internal link pointing to the pillar
    URL.
  Any count outside these bounds or any unpublished placeholder link is a
  FAIL.
* **Source:** `autopilot.md` sections 11 and 13.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `links.daily_max_internal` (default 2, limits 1 to 2; fewer
  is stricter).
* **Weight:** none (rule).
* **Tests:** 1 linked-page link plus 1 published sibling link in daily mode
  passes. 3 internal links fail. A placeholder URL for an unpublished sibling
  fails.

### L10.3 Body-only link position

* **Origin:** owner-designed (port of `ranking-craft.md` section 8).
* **What it does:** Checks that no internal link sits in the first sentence
  or the last sentence of an article. The linked-page link must sit in body
  prose where the reader naturally wants more detail. Placing an internal
  link in the first or last sentence returns a FAIL.
* **Source:** `ranking-craft.md` section 8.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. The position rule is fixed.
* **Weight:** none (rule).
* **Tests:** an internal link in sentence 1 fails. An internal link in the
  final sentence fails. An internal link in a middle body paragraph passes.

### L10.4 BBCode safe-zone guard

* **Origin:** owner-designed (port of `handoff-brief.md`, XenForo add-on
  rules).
* **What it does:** Parses forum post BBCode before suggesting or inserting
  an internal link and forbids placement inside `[QUOTE]`, `[CODE]`,
  `[ICODE]`, existing `[URL]` tags, or user signatures. Any candidate span
  overlapping a forbidden zone is rejected (FAIL).
* **Source:** `handoff-brief.md` (XenForo add-on section).
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `links.forbidden_bbcode_tags` (default: `QUOTE`, `CODE`,
  `ICODE`, `URL`; built-in entries cannot be removed, extras may be added).
* **Weight:** none (rule).
* **Tests:** a candidate anchor inside `[QUOTE]...[/QUOTE]` or
  `[CODE]...[/CODE]` fails. One inside plain post prose passes.

### L10.5 Single-destination-per-post guard

* **Origin:** owner-designed (port of `handoff-brief.md`, XenForo add-on
  rules).
* **What it does:** Checks all existing and proposed internal links in a
  forum post or article after canonicalizing their URLs (C14.1). Forbids
  placing more than one link to the same canonical destination in the same
  post or article. A duplicate destination is a FAIL.
* **Source:** `handoff-brief.md` (XenForo add-on section).
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. Never linking twice to the same destination in one post
  is fixed.
* **Weight:** none (rule).
* **Tests:** a post already linking to `/threads/slug.100/` rejects a second
  suggestion targeting `/threads/other-slug.100/post-5` (same canonical ID).

### L10.6 Self-link and circular-redirect guard

* **Origin:** paper-inspired (RFC 3986 URI normalization).
* **What it does:** Compares the source thread's canonical URL (C14.1)
  against the candidate destination's canonical URL (and any known redirect
  target from L17.1). Rejects any self-link or circular redirect (FAIL).
* **Sources:** T. Berners-Lee, R. Fielding, and L. Masinter, *Uniform
  Resource Identifier (URI): Generic Syntax (RFC 3986)*, IETF 2005
  (https://www.rfc-editor.org/rfc/rfc3986).
* **Clean-room note:** Standard canonical-identity equality check in Java
  and PHP over C14.1 outputs.
* **Settings:** none. Self-links are always forbidden.
* **Weight:** none (rule).
* **Tests:** a post in thread `76365` targeting `/threads/slug.76365/`
  fails.
* **Verified:** 2026-12-02.

### L10.7 Nested-link and overlapping-span guard

* **Origin:** paper-inspired (WHATWG HTML Standard interactive-content
  nesting rule).
* **What it does:** Verifies that the proposed anchor character span does
  not overlap or nest inside any existing `[URL]`, `[MEDIA]`, `[IMG]`, or
  bare autolinked URL in the source post BBCode. Any overlap is a FAIL.
* **Sources:** WHATWG, *HTML Living Standard — The `a` element*
  (https://html.spec.whatwg.org/multipage/text-level-semantics.html#the-a-element).
* **Clean-room note:** Interval-overlap check over parsed BBCode token
  offsets in Java and PHP (fuzz-tested with Jazzer per ADR-0025).
* **Settings:** none. Nested or overlapping links are always forbidden.
* **Weight:** none (rule).
* **Tests:** a proposed span overlapping an existing `[URL]` or `[IMG]` tag
  fails; a disjoint span passes.
* **Verified:** 2026-12-02.

### L10.8 Post-level link density cap

* **Origin:** paper-inspired (Milne & Witten 2008).
* **What it does:** Enforces a maximum internal link density per forum post
  (links per 100 words and absolute cap per post) so existing threads never
  become cluttered with excessive links. Exceeding either cap is a FAIL.
* **Sources:** David Milne and Ian H. Witten, *Learning to Link with
  Wikipedia*, ACM CIKM 2008 (https://doi.org/10.1145/1458082.1458150).
* **Clean-room note:** Simple link-to-word ratio and per-post count gate in
  Java and PHP.
* **Settings:** `links.max_per_100_words` (default 2.0, limits 0.5 to 3.0),
  `links.max_total_per_post` (default 6, limits 1 to 10).
* **Weight:** none (rule).
* **Tests:** a 100-word post with 2 existing links rejects a 3rd link.
* **Verified:** 2026-12-02.

### L10.9 Post-edit optimistic concurrency guard

* **Origin:** paper-inspired (Kung & Robinson 1981).
* **What it does:** Records the SHA-256 hash and `last_edit_date` of the
  source post BBCode when generating a suggestion. Before the XenForo add-on
  inserts the link, it verifies the live post still matches that hash and
  timestamp; if a member edited the post in the meantime, insertion aborts
  safely (FAIL) and requests a fresh suggestion.
* **Sources:** H. T. Kung and John T. Robinson, *On Optimistic Methods for
  Concurrency Control*, ACM TODS 1981
  (https://doi.org/10.1145/319566.319567).
* **Clean-room note:** Standard optimistic hash-check before BBCode write
  in PHP and Java.
* **Settings:** none. Safe concurrency verification is fixed.
* **Weight:** none (rule).
* **Tests:** editing the source post between suggestion generation and
  acceptance aborts insertion without modifying the post.
* **Verified:** 2026-12-02.

### L10.10 Clean URL, render-time tracking, and BBCode safety guard

* **Origin:** owner-designed (port of `handoff-brief.md`, Autotuner
  day-one prerequisite and XenForo add-on; amended by ADR-0096 Gap 97 and
  ADR-0097 Gap 245).
* **What it does:** Verifies that every link placed by the XenForo add-on
  writes a clean canonical URL into `[URL="..."]anchor[/URL]` with zero
  `?meanders=` or UTM query parameters, attaches render-time `data-meanders-*`
  HTML attributes by matching `(post_id, canonical_url,
  normalized_plain_anchor_tokens, occurrence_index)` against active `APPLIED`
  link records (Part 10, Gap 255 / ADR-0097), and **rejects** (FAIL) any
  candidate anchor containing literal `[` or `]` characters or unsafe URL
  characters rather than attempting lossy BBCode bracket escaping.
* **Sources:** `handoff-brief.md` (Autotuner and XenForo add-on sections);
  Part 10 (`ADR-0096`, `ADR-0097`).
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none (clean canonical URLs, render-time `data-meanders-*`
  matching, and `[`/`]` anchor rejection are fixed by Part 10).
* **Weight:** none (rule).
* **Tests:** a link containing `?meanders=` query parameters fails; a rendered
  `<a>` element for an `APPLIED` placement missing `data-meanders-id` fails; an
  anchor containing literal `[` or `]` is rejected cleanly.
* **Verified:** 2026-12-04.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l10.<number>` (for example
  `methods.l10.4`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), and the number of PASS and FAIL results by safety rule.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Method list.** Do you approve all ten safety methods (L10.1 to L10.10)?
   Recommendation: approve them.
