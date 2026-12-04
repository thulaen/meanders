# Ledger and planning

Status: Approved by the owner on 2026-12-03 (ADR-0090, ADR-0096)
Part: 9 of the Meanders specification
Related: [part 5](05-data-and-integrations.md), [part 7](07-methods-framework.md),
[part 11](11-mcp-toolkit-and-policy.md),
[ADR-0005](../adr/0005-no-dataforseo-in-meanders.md),
[ADR-0006](../adr/0006-meanders-never-publishes.md),
[plugin reference files](../../reference/plugin/README.md),
[handoff brief](../handoff-brief.md)

## Context

The seo-cluster-writer plugin chooses articles from Search Console data and
records them in a Claude Sheet ledger with three sheets (Ledger, Pages and
Groups). Its rules live in the reference files copied into
`reference/plugin/skills/seo-cluster/references/`: autopilot, information gain,
natural keywords, ranking craft and the v3 prompt. Meanders must reproduce the
same logic, as settings and policy, so that the plugin can use MCP tools in
place of the Sheet and the browser. This part covers gaps 5, 21 and 55 and the
ledger side of gap 68.

The plugin's DataForSEO steps are not ported (ADR-0005). The Windsor.ai and
browser steps are replaced by Meanders' own data and retrieval. Meanders never
publishes (ADR-0006): the plugin writes, the owner pastes, and Meanders sees
the new thread through its sync.

## Goals and non-goals

### Goals

1. A ledger in PostgreSQL that holds what the three sheets hold, with the same
   rules, history and audit.
2. The plugin's autopilot rules as settings and policy, with every number
   configurable inside limits.
3. Tools that let the plugin ask for candidates, check duplicates, reserve work
   and record results, so two agents never pick the same work.
4. A trial period in which both ledgers run. Part 5 holds its length (a
   setting, default two weeks) and the switch-over test, which passes when the
   dashboard comparison of the two ledgers lists no differences.

### Non-goals

* Writing articles. Claude writes them.
* Reading search volume or keyword difficulty (ADR-0005).
* Editing the live Claude Sheet (rule 6).

## Design

### Ledger tables (`ledger` schema)

All tables carry `site_id`, have row-level security and keep history by
versioning, not by overwriting.

**`article`** (one per planned or written article; the Ledger sheet).

| Column | From sheet column | Notes |
|---|---|---|
| id, site_id, run_date | A | |
| article_type | B | Support, Gap, Expansion |
| tier | C | 1 to 4 |
| linked_page_id | D | Canonical page key (part 2) |
| topic_group_id | E | |
| linked_page_best_search, linked_page_position_at_run | F, G | |
| target_search | H | Normalized and stored with its variant key |
| title, anchor_used | I, J | |
| status | K | Planned, Written, Published, Not found, Not indexed, Expired plan |
| published_page_id | L | Set when the sync finds the thread |
| position_now, last_checked | M, N | |
| note | O | |
| research_link, gain_angles | P, Q | |
| impressions_4w_after | R | |
| data_mode | S | Always the first-party mode in Meanders, since DataForSEO is not used |
| reservation_id | new | The agent or run that holds the plan |

**`page_state`** (the Pages sheet): canonical page, topic group, state (Active,
Holding, Graduated, Retired), support article count, round, first and last
support dates, links in the last 30 days, last link date, position at first
support, position now, last checked, note.

**`topic_group`** (the Groups sheet): name (fixed list in settings), priority
(Normal or Low), last article date, articles in the last six weeks, published
articles six or more weeks old, how many of those had impressions, last
checked, note.

**`reservation`**: id, scope (topic, page or target search), holder, expiry,
status. Reservations expire (default 48 hours, as plans do) and renewal is
explicit.

The real topic group names are settings and never enter the repository
(ADR-0019). The repository holds the schema only.

### Canonical URLs

Every URL is normalized before comparison, counting or storage, with the five
steps of the plugin (autopilot section 3), in this order:

1. Drop the query string and the fragment.
2. Normalize trailing navigation segments (Gap 99 / #3, extending the plugin's
   `autopilot.md` section 3 table):
   * Drop trailing `latest`, `unread`, `reply`, and explicit `page-1` segments
     to the thread root (`/threads/slug.76365/`).
   * **Preserve explicit multi-page thread segments (`page-2`, `page-5`,
     `page-k` for `k >= 2`)** so Google-indexed multi-page thread URLs retain
     their own canonical identity and link targets point to the exact page
     containing the answer.
   * Resolve trailing `post-n` segments via the synced `(post_id -> page_number)`
     mapping to the hosting page URL (`/threads/slug.76365/page-4/` when
     Post #90940 lives on Page 4, or `/threads/slug.76365/` when on Page 1; if
     the post is not yet synced, fall back to thread root until sync resolves
     it).
3. Decode percent-encoding for comparison only. The stored URL is the one
   from the source after steps 1 and 2.
4. Ensure one trailing slash.
5. Use `(site_id, content_type, numeric_id, page_number)` (with `content_type`
   in `thread | resource | external` and `page_number = 1` when omitted, matching
   part 2 / Gap 246) as the page identity so slug renames preserve history,
   Page 1 and Page 4 never collapse into one another, and threads never collide
   with Resource Manager items. Post deletions, splits, merges, or
   `messagesPerPage` changes recompute `(post_id -> page_number)` across the
   whole thread and flag shifted `/page-k/` placed links.

Page variants are summed with an impression-weighted average position. This runs in
the `xenforo` module's `CanonicalUrl` class and is tested with a table of
cases from the plugin plus multi-page thread fixtures. `ledger.check_duplicate`
enforces the backfill-completeness gate (refusing or warning loudly until
initial forum backfill hits `100%`, Gap 121 / #25), uses GSC URL Inspection API
and `sitemap.xml` verification to diagnose `NOT_INDEXED` (Gaps 122, 124 /
#26, #28), pauses reservation and plan-expiry timers while Vacation Mode is
active (Gap 195 / #99), and supports atomic bulk URL-structure migrations
(Runbook 12, Gap 229 / #133).

### Rules as settings and policy

The autopilot's rules become settings (numbers) and policy rules (decisions).
Every number below is a default with limits in the settings module.

| Rule | Plugin value | Setting |
|---|---|---|
| Articles per run | up to 4 | `ledger.run.max_articles` |
| Data end offset | 3 days before today | `guard.fresh.gsc_lag_days` (M1.9) |
| Date range | 90 days, or 28 if history is limited | `ledger.pull.days`, default 90. Meanders has full history, so the 28-day case never occurs and is not ported |
| Impression floor for candidates | 20 | `ledger.candidate.min_impressions` |
| Links per page per run | 1 | `ledger.link.max_per_run` |
| Links per page per 7 days | 1 | `ledger.link.min_gap_days` |
| Links per page per 30 days | 4 | `ledger.link.max_30_days` |
| Spacing of Support articles | 14 days | `ledger.support.spacing_days` |
| Support round size | 3 | `ledger.support.round1_max` |
| Hold after round 1 | 8 weeks | `ledger.support.hold_weeks` |
| Graduate position | top 7 | `ledger.support.graduate_position` |
| Improvement for round 2 | 3 places | `ledger.support.improve_places` |
| Round 2 size | 2 | `ledger.support.round2_max` |
| Plan expiry | 48 hours | `ledger.plan.expiry_hours` |
| Publication check cap | 8 rows | `ledger.check.pub_max` |
| Ranking check cap, age | 10 pages, 14 days | `ledger.check.rank_max`, `ledger.check.rank_age_days` |
| Index check | 28 days, 10 rows | `ledger.check.index_days`, `ledger.check.index_max` |
| Group demotion | 5 articles, under 20 percent, age 6 weeks | `ledger.group.demote_min`, `ledger.group.demote_ratio`, `ledger.group.demote_age_weeks` (ADR-0090) |
| Tier sweet spots | Position 8 (tier 1), position 31 (tier 2), most impressions at a poor match (tier 3), position 1 (tier 4) | `ledger.tier.t1_pos` (8), `ledger.tier.t2_pos` (31), `ledger.tier.t4_pos` (1). Tier 3 has no position setting, because it picks by impressions at a poor match |
| Sibling link | at most 1 | `ledger.link.sibling_max` |
| Total internal links per article | 1 or 2 | `ledger.link.total_min`, `ledger.link.total_max` |
| Close-style anchors per page per 30 days | 1 | `ledger.anchor.close_max_30` |

The tier ladder, state machine and run rules are code in the `ledger` module,
tested against the plugin's text. The exclusions list (autopilot section 9.2:
index and category pages, junk searches, short-lived topics, real-person and
sensitive topics, adult content, gambling promotion, and existing
cannibalization) is a declarative policy for the policy engine (gap 55, part
11), owned by C17 and C13. Patterns that contain site details, such as brand lists, are settings entered in
the first-run wizard, not repository content.

### State machine of a linked page

Active, Holding, Graduated and Retired follow section 8 of the plugin
reference. A transition is computed by one function from the page's history and
the settings, and every transition is written to the audit log with the reason.
A Retired or Graduated page becomes a Support target again only when the owner
names it.

### Run flow

1. **Start.** The plugin asks for a run through the `ledger.start_run` tool. The
   server applies the start-of-run steps of the plugin: publication check from
   the sync, ranking check, expiry of old plans, index check, group health and
   state rules, and returns what changed.
2. **Candidates.** `ledger.get_candidates` builds the pool from Search Console
   data (Pull A), applies exclusions and eligibility, groups candidates by topic
   group and fills the slots by the ladder. It returns up to the run's slots,
   with the reason for each and the reservation.
3. **Target searches.** `ledger.get_targets` returns, for a chosen page, the
   page's own searches and close variants, the support candidates (Pull B) and
   the questions from the knowledge graph. People Also Ask data comes from the
   plugin's own web search, as before.
4. **Duplicate check.** `ledger.check_duplicate` runs the four steps of the
   plugin's check (ledger, Search Console, forum search, outside web search),
   replacing the browser with Meanders' hybrid retrieval and the cannibalization
   family C6. The web search step stays in the plugin, because Meanders has no
   outside search. It returns the verdict and the reason code.
5. **Plan.** The plugin presents the plan to the owner and, on approval, calls
   `ledger.approve_plan`, which writes one Planned row per article and holds
   reservations.
6. **Result.** After writing, `ledger.record_article` sets Written with the
   research link and gain angles. The sync later finds the published thread and
   sets Published and the URL.

The shapes of these tools (inputs, outputs and error codes) are generated
from the module's declarations (part 3). Part 11 holds the tiers and limits.
`ledger.start_run` writes (it expires plans and updates states),
`ledger.get_candidates`, `ledger.get_targets` and `ledger.check_duplicate`
only read, and `ledger.approve_plan` and `ledger.record_article` write. Write
tools require a client-provided key and are idempotent by it. Read tools
accept the key and ignore it, so that all tools share one call shape.

Plugin rules outside the table above are ported the same way, each as a setting
with limits in the settings module. This part holds their values, so they can
be tested from the part alone:

| Rule | Plugin value | Setting |
|---|---|---|
| Not indexed throttle | More than 30 percent of the articles checked over the last 60 days are Not indexed: at most 2 articles per run | `ledger.throttle.ratio`, `ledger.throttle.window_days`, `ledger.throttle.max_articles` |
| Not found | A Written row still unmatched after 42 days | `ledger.publish.not_found_days` |
| Forum search for a Written row | Only rows older than 3 days, oldest first | `ledger.publish.min_age_days` |
| Forum searches per publication check | At most 8 searches (plugin autopilot cap, confirmed by the owner in ADR-0041) | `ledger.publish.max_searches` |
| Late approval recheck | More than 24 hours between plan and approval: re-read the ledger and recheck link limits and duplicates | `ledger.plan.late_approval_hours` |
| Ledger read window | The last 120 days of the Ledger sheet | `ledger.read.days` |
| Duplicate drop rule | Three failed tries on one page, then drop the page | `ledger.dup.max_tries` |
| Linked-page health check | The page loads, is not deleted, moved, locked or redirected, is visible to logged-out visitors and does not contradict the new article | none (a rule) |
| Anchor style rotation | Three styles, close, partial and descriptive. Never repeat an anchor for the same page | none (a rule, with `ledger.anchor.close_max_30`) |

The plugin's postponement during core updates is overridden by ADR-0020: update
windows only flag data and never pause planning.

The plugin reference files are copied into the repository under
`reference/plugin/`, and the section numbers used in this part (3, 6, 8, 9.2)
refer to those copies. A Tier 2 check compares their hashes with a list kept
beside the tests, so a change to a reference file fails the check until this
part is changed to match.

### Information gain, natural keywords, ranking craft and the checker

These reference files port to families:

| Reference | Meanders family |
|---|---|
| info-gain.md | C1 (information gain), C2 (claims) |
| natural-keywords.md | C10 |
| ranking-craft.md | C11, C12, C17 and part of C20 |
| v3-prompt.md rule checker | C9 and the prompt itself, which stays in the plugin |

The rule checker in the plugin is a Python script. It is a reference for the
rules only. Meanders reimplements the checks in Java as C9 methods, and never
runs the script (rule 4).

### Migration

Part 5 describes the export, import, parallel run and switch-over. This part
adds the mapping: each Ledger, Pages and Groups column maps to the tables above
by the table of columns, which is the full set of sheet columns. A row that
cannot map is reported and left out, never guessed. The owner exports a sample
row set so the migration is tested on real shapes.

### Publishing path (gap 5)

Meanders never publishes (ADR-0006). The owner pastes the article. The sync
finds the thread within minutes, and the ledger sets Published with the plugin's logic (autopilot section 6):
it matches recent thread titles against Written rows, then searches the forum
for the title, then for the target search in column H in case the owner
retitled it. A Written row still unmatched after 42 days becomes Not found. A Not found
article frees its target search to be written again, but it still counts
toward its linked page's link limits (links per page per 7 days and per 30
days) for 30 days. The Support spacing and round limits do not carry over. A content-similarity check is
a possible Meanders addition and is not part of the plugin's logic.

## Alternatives considered

* **Keep the Sheet as the ledger.** It cannot enforce reservations and has no
  history or audit, and it cannot be queried by the engines.
* **One generic table for the three sheets.** Simpler, but it hides the state
  machine and makes constraints harder.
* **Port the plugin prompt into Meanders.** Rejected: Claude writes the
  articles, and the prompt belongs to the plugin.

## Cross-cutting concerns

* **Security.** Ledger tools are tiered (part 11). Only the owner can edit
  settings of the rules that guard safety.
* **Privacy.** The ledger holds public page data and article titles. No
  personal data.
* **Testing.** Tests use the plugin's rules as a table of cases: each rule has
  an input history and the expected state. A property test checks that a page
  never exceeds link velocity limits.
* **Observability.** Run metrics: candidates found, excluded by reason, slots
  filled per tier, duplicates found, and time per step.
* **Rollout.** Release 1 (Stage B3, ADR-0089, ADR-0091).

## Open questions

Open questions: none. Resolved by ADR-0029. The accepted recommendations are in
the design: the table of columns is the full set (Migration), reservations
expire after 48 hours like plans (Ledger tables), and exclusion patterns that
need the owner's own words are entered as settings in the first-run wizard,
never in the repository (Rules as settings and policy).
