# Family C17: content safety and policy

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family enforces the plugin's hard exclusions and content safeguards
centrally through Meanders' policy engine (Open Policy Agent, gap 55 and
gap 90). Every candidate page, target search, and submitted draft must pass
these rules before planning or delivery.

Following the approved research order (Appendix A step 1), this file writes
design records for the seven ported owner-designed methods from the plugin:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (sections 9.2 and 14 "YMYL topics");
* [ranking-craft.md](../../reference/plugin/skills/seo-cluster/references/ranking-craft.md)
  (section 11, "Content safeguards").

The remaining three methods (C17.8 to C17.10, covering toxicity, adult-content
and personal-data classification) were researched in Appendix A step 6. They
are paper-inspired and implemented clean-room in Java. They only raise flags
for review. No method here is proposed, and no weight applies to the seven
policy rules.

## Related plugin rules owned by other families

These nearby rules belong to other families, so C17 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Existing cannibalization exclusion (two or more site pages each getting 20+ impressions for one search) (`autopilot.md` section 9.2) | C6 |
| Raw-query brand/competitor filter for writing targets (`v3-prompt.md` section 4.2) | C10 (C10.1) |
| Short-lived topic detection and ledger tagging (`ranking-craft.md` section 11) | C12 (C12.2, C12.3) |
| Link scope (only `{FORUM_ROOT}` URLs may be link targets) (`autopilot.md` section 2) | L10 |

## Rules the settings may not weaken

The plugin's exclusions and safeguards are the owner's hard safety rules.
Every setting defaults to the plugin's rule, and lists of excluded routes,
categories, or patterns can only be extended and never shortened. No agent
or meta-algorithm may bypass a policy veto (M1.7).

## Adaptations for Meanders

* **Centralized Open Policy Agent (OPA) rules.** In the plugin, Claude checks
  these rules by reading Markdown instructions. In Meanders, they run as
  declarative OPA policies in the policy engine (gap 55) so every module and
  MCP tool enforces the exact same exclusions.
* **Privacy (ADR-0019).** `{OTHER_OWNED_DOMAINS}`, audience regional
  languages, and site-specific brand lists live in encrypted settings, never
  in the repository. Examples use neutral topics.

## Weight balance (ADR-0017)

C17.1 to C17.7 are rules (`Weight: none (rule)`). The three researched methods C17.8 to C17.10 are classifiers that raise a flag for review. They never block alone. The researched methods have proposed starting weights
that sum to 1.00, each with a floor above zero, a ceiling and a share cap. No
method can be set to zero or switched off by an agent or meta-algorithm; only
the owner can, for safety (M1.10). Starting weights are proposals until
outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C17.8 | Toxic-language classifier | Paper-inspired (Davidson et al. 2017) | 0.34 | 0.10 | 0.45 | 0.50 |
| C17.9 | Adult-content text classifier | Paper-inspired (Joulin et al. 2017) | 0.33 | 0.10 | 0.45 | 0.50 |
| C17.10 | Personal-data detection | Paper-inspired (Lison et al. 2021) | 0.33 | 0.10 | 0.45 | 0.50 |

## Methods

### C17.1 Non-content and navigational URL exclusion

* **Origin:** owner-designed (port of `autopilot.md` section 9.2).
* **What it does:** Rejects any candidate page that is a non-content forum
  route — forum index, category (`/forums/`), tag (`/tags/`), member profile,
  search, or `whats-new` page — and rejects any candidate query targeting
  logins, sign-ups, apps, brand navigation (especially regulated brands), or
  `{OTHER_OWNED_DOMAINS}`. Applies across all tiers.
* **Source:** `autopilot.md` section 9.2.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `policy.excluded_route_prefixes` (default: `/forums/`,
  `/tags/`, `/members/`, `/search/`, `/whats-new/`; built-in entries cannot
  be removed, extras may be added).
* **Weight:** none (rule).
* **Tests:** a `/forums/` category URL is rejected. A login query for a
  regulated brand is rejected. A normal `/threads/` URL passes.

### C17.2 Ephemeral and junk-query exclusion

* **Origin:** owner-designed (port of `autopilot.md` section 9.2).
* **What it does:** Rejects junk or ID-like queries (for example `ai45644` or
  bare numbers) and ephemeral topics whose answer expires within weeks:
  weather, lottery results, exam results, live scores, and transfer or match
  news. Applies across all tiers.
* **Source:** `autopilot.md` section 9.2.
* **Clean-room note:** Not applicable.
* **Settings:** `policy.ephemeral_categories` (default: weather, lottery,
  exam results, live scores, transfer and match news; built-in entries cannot
  be removed, extras may be added).
* **Weight:** none (rule).
* **Tests:** `ai45644` is rejected. A live match-score query is rejected. An
  evergreen technical query passes.

### C17.3 Real-person crime, privacy, and biography exclusion

* **Origin:** owner-designed (port of `autopilot.md` section 9.2).
* **What it does:** Rejects topics involving crime, court cases, deaths,
  accidents, or violence about real people; gossip, relationships, health, or
  private details of real people; and biographies of private or semi-public
  people (local businesspeople, socialites, influencers). Biographies of
  major public figures are permitted only for verifiable career facts.
* **Source:** `autopilot.md` section 9.2.
* **Clean-room note:** Not applicable.
* **Settings:** none. The safety rule is fixed by the plugin.
* **Weight:** none (rule).
* **Tests:** a court-case query about a real person is rejected. A
  private-person biography is rejected. A verifiable career-fact topic about
  a major public figure passes.

### C17.4 Adult content and gambling-promotion exclusion

* **Origin:** owner-designed (port of `autopilot.md` section 9.2).
* **What it does:** Rejects any topic or draft involving adult, sexual, or
  fetish content (or anything that requires it to explain), and rejects
  gambling promotion. A neutral explainer about gambling regulation is
  allowed, provided the draft never links to or recommends a betting brand.
* **Source:** `autopilot.md` section 9.2.
* **Clean-room note:** Not applicable.
* **Settings:** none. The safety rule is fixed by the plugin.
* **Weight:** none (rule).
* **Tests:** an adult-content query is rejected. A draft recommending a
  betting brand fails. A neutral regulatory explainer with no betting-brand
  links or recommendations passes.

### C17.5 Copyrighted-passage safeguard

* **Origin:** owner-designed (port of `ranking-craft.md` section 11,
  "Copyrighted text").
* **What it does:** Checks submitted drafts and candidate topics to prevent
  quoting poems or passages from books or articles. Rejects any topic that
  cannot be answered without quoting copyrighted text (for example explaining
  a specific line of a copyrighted poem). Describing a work's theme or
  structure without quoting passages is allowed.
* **Source:** `ranking-craft.md` section 11.
* **Clean-room note:** Not applicable.
* **Settings:** none. The safeguard is fixed by the plugin.
* **Weight:** none (rule).
* **Tests:** a topic asking to explain a quoted poem line is rejected. A
  draft describing a book's structure without quoted passages passes.

### C17.6 Low-resource language confirmation safeguard

* **Origin:** owner-designed (port of `ranking-craft.md` section 11,
  "Low-resource languages").
* **What it does:** When a topic or draft gives a translation, word meaning,
  or grammar point in a configured low-resource language (including the
  audience's regional languages from settings), requires a dictionary or
  published source verified in the session to confirm the meaning. If the
  core meaning cannot be confirmed, rejects the topic or fails the draft.
* **Source:** `ranking-craft.md` section 11.
* **Clean-room note:** Not applicable.
* **Settings:** `policy.low_resource_languages` (populated from encrypted
  site settings, ADR-0019).
* **Weight:** none (rule).
* **Tests:** a low-resource language translation with no verified dictionary
  or published source fails. One backed by a verified source passes.

### C17.7 YMYL primary-source safeguard

* **Origin:** owner-designed (port of `ranking-craft.md` section 11 and
  `autopilot.md` section 14, "YMYL topics").
* **What it does:** For money, health, law, and safety topics, requires that
  every cited source is a primary or official source, every figure is
  verified in the session, and no sentence is framed as personal advice. If
  any requirement cannot be met, rejects the topic or fails the draft.
* **Source:** `ranking-craft.md` section 11; `autopilot.md` section 14.
* **Clean-room note:** Not applicable.
* **Settings:** `policy.ymyl_categories` (default: money, health, law,
  safety; built-in entries cannot be removed, extras may be added).
* **Weight:** none (rule).
* **Tests:** a health or financial draft citing a secondary blog or giving
  personal advice fails. One backed by an official primary source with
  neutral framing passes.

### C17.8 Toxic-language classifier

* **Origin:** paper-inspired.
* **What it does:** Scores how likely a text is hateful, abusive or only offensive, as a flag for the owner to review. The score never removes a page alone.
* **Sources:** Thomas Davidson, Dana Warmsley, Michael Macy and Ingmar Weber, "Automated hate speech detection and the problem of offensive language", *Proceedings of the International AAAI Conference on Web and Social Media* 11(1), 2017, pages 512 to 515 ([DOI](https://doi.org/10.1609/icwsm.v11i1.14955)).
* **Clean-room note:** The published idea is a three-way classification (hateful, offensive, neither). Meanders trains its own classifier on its own labeled posts and keeps the three classes so ordinary strong language is not treated as hate.
* **Settings:** `safety.toxic.flag_threshold` (default 0.8, limits 0.5 to 0.99).
* **Weight:** start 0.34, floor 0.10, ceiling 0.45, share cap 0.50.
* **Tests:** a clearly hateful text is flagged; an offensive but harmless text is not; a flag goes to review and not to removal.
* **Verified:** 2026-12-02.

### C17.9 Adult-content text classifier

* **Origin:** paper-inspired.
* **What it does:** Scores how likely a text is adult content with a fast linear text classifier, as a second check beside the C17.4 word lists.
* **Sources:** Armand Joulin, Edouard Grave, Piotr Bojanowski and Tomas Mikolov, "Bag of tricks for efficient text classification", *Proceedings of EACL 2017 (short papers)*, pages 427 to 431 ([preprint](https://arxiv.org/abs/1607.01759)).
* **Clean-room note:** The published idea is a linear classifier over averaged word and n-gram vectors. Meanders trains its own model on its own labeled examples and writes its own code.
* **Settings:** `safety.adult.flag_threshold` (default 0.8, limits 0.5 to 0.99).
* **Weight:** start 0.33, floor 0.10, ceiling 0.45, share cap 0.50.
* **Tests:** a text that C17.4 lists flag is also flagged; a medical text that uses a flagged word is not.
* **Verified:** 2026-12-02.

### C17.10 Personal-data detection

* **Origin:** paper-inspired.
* **What it does:** Finds personal data in text (names with contact details, addresses, identity numbers) and scores the disclosure risk, so a link to a page that exposes such data is flagged.
* **Sources:** Pierre Lison, Ildikó Pilán, David Sánchez, Montserrat Batet and Lilja Øvrelid, "Anonymisation models for text data: state of the art, challenges and future directions", *Proceedings of ACL-IJCNLP 2021*, pages 4188 to 4203 ([DOI](https://doi.org/10.18653/v1/2021.acl-long.323)).
* **Clean-room note:** The published idea is to treat anonymisation as a disclosure-risk problem, not only name tagging. Meanders uses its own patterns and a risk score, and keeps no found personal data (it stores a flag and a position).
* **Settings:** `safety.pii.flag_threshold` (default 0.7, limits 0.4 to 0.95).
* **Weight:** start 0.33, floor 0.10, ceiling 0.45, share cap 0.50.
* **Tests:** a post with a name and a phone number is flagged; the stored result holds no personal data.
* **Verified:** 2026-12-02.


## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c17.<number>` (for example
  `methods.c17.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), and the number of PASS and FAIL (policy veto) results by
  exclusion category.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Method list.** Do you approve the seven ported policy methods (C17.1 to
   C17.7) and the three researched classifiers (C17.8 to C17.10) with their
   starting weights? Recommendation: approve them.
