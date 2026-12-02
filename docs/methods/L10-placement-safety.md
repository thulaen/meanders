# Family L10: placement safety

Status: Draft for owner review
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family enforces where internal links may and may not be placed, both in
new articles and in existing forum posts edited by the XenForo add-on.

Following the approved research order (Appendix A step 1), this file writes
design records for the five ported owner-designed methods from the plugin and
handoff brief:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (sections 2, 11, and 13);
* [ranking-craft.md](../../reference/plugin/skills/seo-cluster/references/ranking-craft.md)
  (section 8);
* [handoff-brief.md](../handoff-brief.md) (XenForo add-on section).

The remaining five method slots (L10.6 to L10.10) are scheduled for research
in Appendix A steps 4 and 6. No method here is proposed, and no composite
score or weight applies to these five safety rules.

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

## Open questions

1. **Method list.** Do you approve the five ported safety methods (L10.1 to
   L10.5), with L10.6 to L10.10 scheduled for research in Appendix A steps 4
   and 6? Recommendation: approve them.
