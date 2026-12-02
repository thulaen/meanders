# Ledger and planning

Status: Approved by the owner on 2026-12-02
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
4. A trial period in which both ledgers run (part 5).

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
steps of the plugin (autopilot section 3): drop query and fragment, drop
`latest`, `unread`, `post-n`, `page-n` and `reply` segments, decode
percent-encoding for comparison, ensure one trailing slash, and use the
numeric id at the end of a thread or resource slug as the identity. Page
variants are summed with an impression-weighted average position. This runs in
the `xenforo` module's `CanonicalUrl` class and is tested with a table of
cases from the plugin.

### Rules as settings and policy

The autopilot's rules become settings (numbers) and policy rules (decisions).
Every number below is a default with limits in the settings module.

| Rule | Plugin value | Setting |
|---|---|---|
| Articles per run | up to 4 | `ledger.run.max_articles` |
| Data end offset | 3 days before today | `guard.fresh.gsc_lag_days` (M1.9) |
| Date range | 90 days, or 28 if history is limited | `ledger.pull.days` (Meanders has full history, so 90) |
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
| Group demotion | 5 articles, under 20 percent | `ledger.group.demote_min`, `ledger.group.demote_ratio` |
| Tier sweet spots | 8, 31, poor match, 1 | `ledger.tier.t1_pos`, `t2_pos`, `t4_pos` |
| Sibling link | at most 1 | `ledger.link.sibling_max` |
| Total internal links per article | 1 or 2 | `ledger.link.total_min`, `total_max` |
| Close-style anchors per page per 30 days | 1 | `ledger.anchor.close_max_30` |

The tier ladder, state machine and run rules are code in the `ledger` module,
tested against the plugin's text. The exclusions list (autopilot section 9.2:
index and category pages, junk searches, short-lived topics, real-person and
sensitive topics, adult content, gambling promotion, and existing
cannibalization) is a declarative policy for the policy engine (gap 55, part
11), owned by C17 and C13. Patterns that contain site details are settings, not
repository content.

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
only read, and `ledger.approve_plan` and `ledger.record_article` write. A call
is idempotent by a client-provided key.

Plugin rules not in the table above (the throttle on Not indexed articles, the
42-day Not found rule, the 24-hour late-approval recheck, the 120-day ledger
read, the three-tries drop rule, the linked-page health check and anchor-style
rotation) are ported the same way, each as a setting with limits. The plugin's
postponement during core updates is overridden by ADR-0020: update windows only
flag data and never pause planning.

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
by the table of columns. A row that cannot map is reported and left out, never
guessed.

### Publishing path (gap 5)

Meanders never publishes (ADR-0006). The owner pastes the article. The sync
finds the thread within minutes, and the ledger sets Published with the plugin's logic (autopilot section 6):
it matches recent thread titles against Written rows, then searches the forum
for the title, then for the target search in column H in case the owner
retitled it. A Written row still unmatched after 42 days becomes Not found. The
limits stay in force for 30 days after Not found. A content-similarity check is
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
* **Rollout.** Phase 1.

## Open questions

1. **Sheet columns.** Are the sheet columns above the full set that you use?
   Recommendation: yes. Export a sample row set so the migration is tested on
   real shapes.
2. **Reservation expiry.** Is 48 hours right for reservations? Recommendation:
   yes, the same as the plugin's plan expiry.
3. **Exclusion patterns.** Which exclusion patterns need your own words (for
   example brand lists)? Recommendation: enter them as settings in the
   first-run wizard, never in the repository.
