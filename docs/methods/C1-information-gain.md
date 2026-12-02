# Family C1: information gain and novelty

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Sources checked: 2026-12-02

## Purpose

Information gain measures how much a page or draft tells a reader that the
reader has not already seen. Meanders uses it to refuse thin or overlapping
content, to choose what to support, and to decide which internal links add
something new for a reader.

The family has 10 methods. Seven port the owner's information gain audit
from the plugin
([info-gain.md](../../reference/plugin/skills/seo-cluster/references/info-gain.md)).
Two are inspired by a patent family. They are researched in this pilot,
earlier than the approved order in Appendix A, which does the ported members of
each family first and the other methods later. The pilot does both for C1 so
the owner can judge the record format. One method (C1.10) was proposed by an agent and approved by the owner in
ADR-0029, so the family has 10 methods.

## How the methods fit together

1. C1.1 builds the **seen set**.
2. C1.2 breaks it into **claims** and labels each claim.
3. C1.3 finds the **gain claims** a draft adds.
4. C1.4 checks the **thresholds**, and C1.5 checks where the gain sits.
5. C1.6 stops the same gain angle from being reused.
6. C1.7 writes the **report line**.
7. C1.8 and C1.9 add two learned scores. C1.10 re-checks old pages
   over time.

The plugin builds the seen set from live search results. Meanders has no
source of live results (ADR-0005), so the seen set differs (see C1.1). Part 9
lists every place the port departs from the plugin.

## Rules the settings may not weaken

The plugin's thresholds are the owner's rules. Appendix A asks Meanders to
reproduce them. Every setting below defaults to the plugin's value, and its
limits allow only the same rule or a stricter one. A looser value needs a new
owner decision.

## Composite novelty score

The rule-based audit (C1.1 to C1.7) decides whether a draft may be written.
The scoring methods produce one composite number from 0 to 1 that other
modules read, such as the link ranking and the search model.

| Component | Method | Starting weight | Floor | Ceiling and share cap |
|---|---|---|---|---|
| Gain ratio from the audit | C1.4 | 0.55 | 0.30 | 0.75 |
| Learned novelty score | C1.8 | 0.25 | 0.05 | 0.45 |
| Reader-history novelty | C1.9 | 0.15 | 0.05 | 0.30 |
| Decay adjustment | C1.10 | 0.05 | 0.02 | 0.15 |

Weights are normalized to sum to 1 after each change. The normalization is a
projection that respects every floor and ceiling in the table, so no weight
leaves its band. Because the weights sum to 1, the ceiling of a weight and its
share cap are the same number, so the table shows one column. Floor, ceiling
and the starting weight are settings with these defaults. Part 7 sets the
limits on the settings themselves.

**The starting weights are proposals.** C1.10 is approved (ADR-0029). If a later change
removes it, its row is removed and the other three starting weights are scaled
to sum to 1 (0.58, 0.26 and 0.16, rounded).

Reasons for the starting values (all are proposals, because no outcome data
exists yet):

* **C1.4 leads.** It is the owner's proven rule from the plugin, and it can
  be checked claim by claim.
* **C1.8 and C1.9 start smaller.** They are learned scores with no training
  data yet. They can grow, up to their ceilings, only if forward-in-time
  tests show they predict outcomes.
* **C1.10 starts smallest.** It is an adjustment, not a primary signal.
* **Floors above zero.** No method is switched off or set to zero (ADR-0017).
  A floor is small for the learned scores, so a poor method barely counts.
* **Ceilings.** No component may exceed its ceiling. The C1.4 floor of 0.30
  means the claim-by-claim evidence always carries at least 30% of the
  composite, and each learned component stays below its own ceiling.
* **Scope of the share cap.** ADR-0017 also asks for a cap on a method's share
  of the total across all methods (M1.1). That catalog-wide cap is set
  separately. The ceiling in this table limits a component only within this
  composite.
* **Before training.** C1.8 has no trained model until `min_training_pairs`
  is reached. Until then its score is published with an "untrained" flag and
  its weight is held at the floor, so the composite leans on the other
  components. It is not switched off.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c1.<number>` (for example `methods.c1.8`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and nothing can switch the method
  off (ADR-0017).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the distribution of its outputs, its current weight at each
  tuning cycle, and the share of inputs flagged low-confidence or untrained.

## Methods

### C1.1 Seen-set builder

* **Origin:** owner-designed (port of the audit, section 1).
* **What it does:** Builds the set of pages a reader of a topic has probably
  already seen. The plugin uses the top search results, the answers shown on
  the results page, and the site's own pages. Meanders adapts it:
  the site's own pages (the linked page, the ledger, and pages in the same
  topic group over the last 90 days), Search Console queries and pages for
  the topic, and external pages that Claude fetches and submits with a draft
  through the MCP tools. Pages are read once, for their main content only,
  ignoring navigation, ads and comments inside the page. The method skips
  results that are forums with no content, video-only pages and pages that
  won't load, and it records how many pages were usable. The plugin widens the
  results until there are 3 usable pages. Meanders can't widen results, so
  fewer than 3 usable external pages marks the topic low-confidence.
  The plugin's People Also Ask and featured snippet steps have no source in
  Meanders and are dropped.
* **Source:** the plugin's `info-gain.md`, section 1. No patent or paper.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `seenset.site_window_days` (default 90, limits 90 to 365, so
  it never looks back less than the plugin does),
  `seenset.min_external_pages` (default 3, limits 3 to 8, never below the
  plugin's 3), `seenset.max_external_pages` (default 8, limits 5 to 12, never
  below the minimum, and never fewer than the plugin's top 5).
* **Weight:** none (rule).
* **Tests:** golden fixtures with a known seen set. A topic with fewer than 3
  usable external pages is marked low-confidence. Video-only and unloadable
  pages are skipped. Navigation text inside a page is ignored.

### C1.2 Claim map

* **Origin:** owner-designed (port of section 2).
* **What it does:** Reduces each seen page to short single-fact claims and
  compares meanings, not wording. Equal claims merge across pages, and each
  merged claim is counted. A claim in three or more pages is **consensus**.
  A claim in one or two pages is **thin**. A claim on the site's own pages is
  **site-owned**. The map stays in working notes and never reaches an article.
  Only the counts appear in the report.
* **Source:** the plugin's `info-gain.md`, section 2. The claim extraction
  itself is NLP technique 9 and belongs to family C2.
* **Clean-room note:** Not applicable.
* **Settings:** `claims.consensus_min_pages` (default 3, limits 2 to 3, so it
  can be stricter than the plugin but never looser),
  and no setting for the merge threshold. Family C2 owns that threshold, and
  C1 never loosens it. The "thin" label follows the consensus setting: with a
  setting of 2, thin means a claim in one page.
* **Weight:** none (rule).
* **Tests:** the plugin's own example: two claims with different wording but
  the same meaning merge. Counts per label are correct.

### C1.3 Gain-claim finder

* **Origin:** owner-designed (port of section 3).
* **What it does:** Finds the claims a draft makes that appear in none of the
  seen pages. It ranks them by strength: a precise figure or spec from a
  primary source, a correction of a common claim (stated plainly, without
  naming who got it wrong), a failure mode or cost, a worked scenario with
  verified numbers (never invented experience), the next question a reader
  would ask, and a connection between two separate facts. Every gain claim
  must be verified in this session against a fetched source. An unverifiable
  claim is dropped, not softened. A reworded consensus claim is not gain. In
  Meanders the "next question" type draws on Search Console queries and
  Claude's own research, because People Also Ask is unavailable.
* **Source:** the plugin's `info-gain.md`, section 3.
* **Clean-room note:** Not applicable.
* **Settings:** none for the type order. The six types and their order are
  fixed, because C1.4 requires one gain claim from the first three.
  `gain.require_verified` is on and cannot be turned off.
* **Weight:** none (rule).
* **Tests:** a draft with a reworded consensus claim finds no gain. A draft
  with an unverified claim drops it.

### C1.4 Gain thresholds and ratio

* **Origin:** owner-designed (port of section 4).
* **What it does:** Checks that a draft passes four limits before it is
  written: at least 2 verified gain claims with at least one of the first
  three types; consensus claims under about half of the substantive claims;
  zero site-owned claims re-explained; and a gain ratio at or above a target.
  The gain ratio is (gain claims plus half the thin claims) divided by all
  substantive claims. The plugin aims for 0.35 or more and never writes below
  0.25. A failing draft is handled in two ways. In cluster-planning mode the
  node is flagged as low-gain and a sharper replacement is proposed. In the
  daily mode the next target search for that linked page is tried, and after
  three failures the slot is skipped.
* **Source:** the plugin's `info-gain.md`, section 4.
* **Clean-room note:** Not applicable.
* **Settings:** `gain.min_claims` (default 2, limits 2 to 6),
  `gain.consensus_share_max` (default 0.5, limits 0.3 to 0.5),
  `gain.ratio_target` (default 0.35, limits 0.35 to 0.6, so the aim never
  falls below the plugin's 0.35), `gain.ratio_floor` (default 0.25, limits
  0.25 to 0.4, never above the target).
* **Weight:** the gain ratio is the leading component of the composite score
  (see the table above).
* **Tests:** boundary tests at 0.25, 0.35 and just below each limit. A draft
  at exactly the limits passes. A setting outside its limits is rejected.

### C1.5 Gain placement

* **Origin:** owner-designed (port of section 5).
* **What it does:** Checks that the strongest gain claim sits in the
  introduction or the first section, stated as a plain fact and not announced
  (a phrase such as "most guides miss" is banned framing). The remaining gain
  claims spread across sections, so no section is pure consensus, and the
  research link supports a gain claim where possible.
* **Source:** the plugin's `info-gain.md`, section 5.
* **Clean-room note:** Not applicable.
* **Settings:** none for the placement rule. The strongest gain claim must
  sit in the first section, and no section may be consensus only
  (`gain.max_consensus_only_sections` is fixed at 0). Both stay at the plugin's
  rule and cannot be turned off.
* **Weight:** none (rule).
* **Tests:** a draft with its strongest claim in the last section fails. A
  draft that announces its gain with banned framing fails.

### C1.6 Gain-angle reuse guard

* **Origin:** owner-designed (port of section 6).
* **What it does:** Stops the same gain angle or research link from being used
  twice. In the daily mode it reads the ledger's gain angle and research link
  columns for the topic group, and the window is 90 days. In cluster-planning
  mode, the footer of earlier articles lists the angles and links, and none
  may be reused within the cluster, with no time window.
* **Source:** the plugin's `info-gain.md`, section 6, and the ledger columns in
  `autopilot.md`.
* **Clean-room note:** Not applicable.
* **Settings:** `gain.reuse_window_days` (default 90, limits 90 to 365, so it
  can be longer than the plugin's window but never shorter).
* **Weight:** none (rule).
* **Tests:** the same angle 89 days apart is rejected, and 91 days apart is
  accepted. A reused angle within one cluster is rejected.

### C1.7 Gain report line

* **Origin:** owner-designed (port of section 7).
* **What it does:** Writes the single check-block line that reports the seen
  set size, the counts of gain, thin and consensus claims, the ratio and the
  strongest gain type. In Meanders the line is a field of the audit result,
  returned by the MCP tool.
* **Source:** the plugin's `info-gain.md`, section 7.
* **Clean-room note:** Not applicable.
* **Settings:** none.
* **Weight:** none (rule).
* **Tests:** the line format matches the plugin's format exactly.

### C1.8 Learned novelty scorer

* **Origin:** patent-inspired.
* **What it does:** Predicts a number from 0 to 1 for how much a page adds
  beyond a set of pages a reader already has. It reads compact representations
  of the page and of the seen set, and returns a score. The score complements
  the claim-by-claim ratio in C1.4. It is cheaper to compute for many pages,
  and it can score pages that C1.2 has not yet mapped.
* **Sources:** a family of four filings from one filer: four granted patents,
  and the published application that became the first of them. The four
  granted patents were read on the Google Patents page of each number on
  2026-12-02, and every claim of each was read. The published application was
  identified on the same site, and its claims were not read separately.

| Document | Title | Filer | Filed | Granted or published | Status shown |
|---|---|---|---|---|---|
| US11354342B2 | Contextual estimation of link information gain | Google LLC | 2018-10-18 | granted 2022-06-07 | Active |
| US11720613B2 | Contextual estimation of link information gain | Google LLC | 2022-04-22 | granted 2023-08-08 | Active |
| US12013887B2 | Contextual estimation of link information gain | Google LLC | 2023-06-27 | granted 2024-06-18 | Active |
| US12326889B2 | Contextual estimation of link information gain | Google LLC | 2024-05-07 | granted 2025-06-10 | Active |
| US20200349181A1 | Contextual estimation of link information gain | Google LLC | 2018-10-18 | published 2020-11-05 | Granted (the application that became US11354342B2) |

* **What the claims cover, in our words:** Every independent claim in the four
  patents compares candidate documents with documents a person has already
  seen on one topic. It scores how much new information each candidate adds,
  then uses the scores to choose, order or present candidates. The claims
  differ in the setting:
  * an assistant answering free-form questions, where earlier documents were
    already presented (first patent, claim 1);
  * documents the person opened, with candidates the person has not opened
    (first patent, claims 5 and 10);
  * a search query, with the results ranked by score (second patent);
  * a follow-up request after the most relevant result was given, with the
    remaining results scored against that result (third patent);
  * a first query and a second query on one topic, where a learned model
    scores two candidate contents for the second query against the content
    shown for the first (fourth patent).

  The dependent claims add details: semantic vectors or embeddings as model
  inputs, a neural network, a model trained on embedding pairs that carry
  scores, a marker for content already presented, ranking the candidates by
  score, extracting the new information and showing it beside a result link,
  and, after a person returns to a results page, showing the new documents
  while leaving out the one already opened. In the second, third and fourth
  patents, the system and medium independent claims repeat the method claim
  in other forms. The first patent has one system claim (claim 10) that
  repeats its claim 5 and adds a selecting step, and it has no medium claim.
* **Clean-room note:**
  * **Published idea:** score a document by how much it adds beyond what a
    person has already seen on the same topic.
  * **How C1.8 differs:** It runs offline over the site's pages and over drafts
    that Claude submits. There is no assistant, no live query and no per-user
    history. The seen set comes from C1.1, not from one person's session. The
    output is a score for other modules and a gate for drafts. It never
    presents results to a person.
  * **Written independently:** Features and model are Meanders' own. The
    features are claim overlap from C1.2, embedding distance to the seen set
    and counts of verified gain claims. The model is small and transparent
    (gradient boosted trees, with per-feature explanations). The training
    labels come from audit results and later search outcomes. No claim text,
    formula or wording from the patents is used.
  * **Caution:** Using embeddings as inputs and training a model are common
    techniques that some dependent claims mention. This record is not a legal
    opinion, and it doesn't claim that any design choice avoids any claim.
    Legal advice is needed before commercial use (Appendix A).
* **Label:** "Inspired by a patent family on contextual information gain".
  Meanders makes no claim that any search engine uses it.
* **Settings:** `novelty.min_training_pairs` (default 500, limits 100 to
  5000), `novelty.recalibrate_days` (default 30, limits 7 to 90). The method
  has no on/off setting. A feature flag hides it only until it is built.
* **Weight:** starting 0.25, floor 0.05, ceiling and share cap 0.45.
* **Tests:** monotonicity (adding a page to the seen set that already covers a
  draft's claims never raises the score), forward-in-time validation, and
  calibration plots.
* **Verified:** 2026-12-02. All claims of the four granted patents were read.
  Not read: the prosecution history, and the published application's claims
  separately.

### C1.9 Reader-history novelty

* **Origin:** patent-inspired (same family as C1.8).
* **What it does:** Scores how much a page adds for people who have already
  read a given set of pages, using aggregated GA4 session paths. It tells the
  link ranking which destination adds the most for readers arriving from a
  given source page. For example, if most readers of page A went on to B, a
  link from A to C is more useful when C adds something B does not.
* **Sources:** the same patent family as C1.8. The idea of conditioning the
  score on what the reader has already viewed comes from the same patent
  family. In the claims, the viewing history is documents a user accessed or
  was shown earlier.
* **Clean-room note:**
  * **Published idea:** the score depends on what the person has already
    viewed.
  * **How C1.9 differs:** Meanders never keeps individual reader histories. It
    uses aggregated, anonymous page-to-page paths from GA4 with a minimum
    count, so no person can be identified. It scores destinations for link
    suggestions, and it never reorders results for a person.
  * **Written independently:** The path aggregation, the minimum count rule
    and the use in link ranking are Meanders' own designs.
  * **Caution:** as for C1.8, this is not a legal opinion.
* **Label:** "Inspired by a patent family on contextual information gain".
* **Settings:** `reader.min_path_count` (default 30, limits 10 to 500),
  `reader.path_window_days` (default 90, limits 28 to 365).
* **Weight:** starting 0.15, floor 0.05, ceiling and share cap 0.30.
* **Tests:** paths below the minimum count are ignored. No output can be
  traced to one session. Scores change when a path becomes common.
* **Verified:** 2026-12-02, as for C1.8.

### C1.10 Gain decay tracker

* **Origin:** proposed by an agent and approved in ADR-0029, with a published idea behind its
  redundancy measure (researched in Appendix A step 6). The decay application
  is the agent's design and needs the owner's approval. It doesn't count toward
  the family until approved. If approved, it becomes paper-inspired.
* **What it does:** Re-checks published pages over time. As other pages repeat
  a gain claim, the claim slowly becomes consensus, so a page's novelty
  falls. The tracker re-runs C1.2 on the topic at set intervals and lowers the
  page's decay adjustment when its former gain claims have become consensus.
  It lets the link ranking and the search model prefer pages that still add
  something.
* **Sources:** Yi Zhang, Jamie Callan and Thomas Minka, "Novelty and
  redundancy detection in adaptive filtering", *Proceedings of SIGIR 2002*,
  pages 81 to 88 ([DOI](https://doi.org/10.1145/564376.564393)). The TREC Novelty
  Track papers below are background only.
* **Clean-room note:** The published idea is to score a document's
  redundancy against documents already seen, with a threshold, using cosine
  similarity or a language-model mixture. Meanders applies that idea over time
  to its own claim map (C1.2), and writes its own recheck schedule and its own
  drop rule.
* **Settings:** `decay.recheck_days` (default 90, limits 30 to 365),
  `decay.min_drop` (default 0.1, limits 0.05 to 0.3).
* **Weight:** starting 0.05, floor 0.02, ceiling and share cap 0.15 (see the
  provisional note above).
* **Tests:** a page whose gain claims become consensus scores lower after a
  recheck. A page with unchanged claims keeps its score.
* **Verified:** 2026-12-02.

## Background papers read for context

These are not sources of any method in this family. They describe the same
problem and may guide the evaluation of C1.8. Only the first page of each was
read, to confirm title and authors.

| Paper | Authors | Venue | Link |
|---|---|---|---|
| Overview of the TREC 2003 Novelty Track | Ian Soboroff, Donna Harman | TREC 2003, NIST | https://trec.nist.gov/pubs/trec12/papers/NOVELTY.OVERVIEW.pdf |
| Overview of the TREC 2004 Novelty Track | Ian Soboroff | TREC 2004, NIST | https://trec.nist.gov/pubs/trec13/papers/NOVELTY.OVERVIEW.pdf |
| Novelty Detection: The TREC Experience | Ian Soboroff, Donna Harman | NIST paper (venue not confirmed) | https://www-nlpir.nist.gov/works/papers/soboroff/hlt-novelty.pdf |

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Method list.** Do you approve the nine established methods, and do you
   approve C1.10 (approved in ADR-0029)? Recommendation: approve C1.10, because pages
   lose novelty as other sites copy their claims, and a decay adjustment at
   the lowest weight costs little.
2. **Composite weights.** Do you approve the starting weights, floors and
   ceilings in the table above as proposals for the tuner to improve?
   Recommendation: approve them, and revisit after the first forward-in-time
   tests.
3. **Record format.** Is this format what you want for the remaining
   families (C2 to C20, L1 to L20 and M1 to M5)? Recommendation: keep it, and
   produce one family per commit.
4. **Patent coverage.** I read all claims of the four granted patents. I did
   not read the prosecution history or search for other patents on novelty
   scoring. Do you want a wider search? Recommendation: no wider search for
   C1. A wider search fits better when the family C4 and C7 research starts.
