# Domain model, glossary and multi-site readiness

Status: Approved by the owner on 2026-12-03 (ADR-0092, ADR-0096)
Part: 2 of the Meanders specification
Related: [part 1](01-context-goals-non-goals.md),
[part 3](03-architecture.md), [part 21](21-search-model.md),
[ADR-0018](../adr/0018-search-model-module.md),
[ADR-0025](../adr/0025-enterprise-spring-apache-and-java-additions.md),
[handoff brief](../handoff-brief.md)

## Context

Every other part uses the same nouns: page, link, suggestion, ledger entry,
site. Without one model, modules would each invent their own, and
the data would drift. This part defines the core entities, how they relate,
and how a site identifier keeps the model ready for more than one site
(gaps 66 and 67).

## Goals and non-goals

### Goals

1. One shared vocabulary, with a glossary that agents and the dashboard use.
2. A core domain model that each module can own a part of, with no table
   shared between modules.
3. A `site_id` on every record that belongs to a site, enforced by row-level
   security (RLS).
4. Stable identifiers that survive XenForo edits, moves and deletions.

### Non-goals

* Column-level schemas. Each module part gives its own tables. This part
  fixes names, keys and relations.
* Running more than one site in release 1. The model is ready, but release 1
  has one site (part 1).

## Design

### Core entities

| Entity | Meaning | Owning module |
|---|---|---|
| Site | One forum and its settings, with a `site_id` | Settings and profiles |
| Page | A forum thread, resource or other URL that can receive links | Ingestion: XenForo |
| Post | One message inside a page, the place where a link sits | Ingestion: XenForo |
| External page | An owned page outside the forum path. It counts for duplicate checks and is never a link target | Ingestion: XenForo |
| Query | A Search Console query string, with its history | Ingestion: Google |
| Chunk | A slice of a post, cut at topic shifts, with a 1024-dimension embedding. Size limits are in the Chunk size rule below | Embedding and indexing |
| Entity | A person, product, place or concept found in text | Knowledge graph |
| Topic group | A set of related pages that the owner names. The real names are settings | Ledger and planning |
| Ledger entry | A record of an article, a linked page or a decision, used to prevent repeats | Ledger and planning |
| Suggestion | A proposed link from a source post to a destination page, with an anchor | Link graph and methods |
| Decision | The owner's accept, reject (with a reason code) or edit of a suggestion | XenForo bridge |
| Placed link | An accepted link stored as clean BBCode `[URL="..."]anchor[/URL]`, with render-time `data-meanders-*` tracking attributes (part 10) | XenForo bridge |
| Method | One scoring, checking or selection technique with settings, tests and a flag | Methods engines |
| Setting | One configurable value with default, limits, tooltip and versions | Settings and profiles |
| Experiment | A test of a configuration, with groups, window and result | Ranking and learning |
| Model version | One trained or downloaded model in the registry | Ranking and learning, Model hub |
| Job | One unit of leased work with a checkpoint | Jobs and workflows |
| Audit event | One recorded change or access, never edited | Observability and audit |

### Relations

* A site has many pages, queries, topic groups, settings and ledger entries.
* A page has many posts. A post has many chunks.
* A page mentions many entities, and an entity appears on many pages.
* A query lands on pages. The lands-on edge carries daily clicks, impressions
  and position.
* A suggestion links one source post to one destination page. It has one
  anchor and zero or one decision. An accepted suggestion becomes one placed
  link.
* A ledger entry points to zero or more pages and to one topic group.
* An experiment points to settings versions and to the pages in each group.
  Within one experiment a page sits in exactly one group, so a page is never
  both treated and control.

The knowledge graph (part 6) and the link graph (part 6) are built over these relations, and the graph store is Apache AGE inside PostgreSQL (ADR-0010).

### Identifiers

* **Internal key.** Every row has a `uuid` primary key that Meanders assigns
  and never reuses.
* **Source key (Gap 246 / ADR-0097).** A page is uniquely keyed by
  `(site_id, content_type, xenforo_id, page_number)` where `content_type` is
  `thread`, `resource`, or `external` and `page_number >= 1` (`1` when omitted),
  so multi-page threads (`/page-4/` vs Page 1) never collapse and XenForo
  threads and Resource Manager items with matching numeric IDs never collide.
  When an earlier post is deleted, split, merged, or `messagesPerPage` changes,
  sync recomputes `(post_id -> page_number)` across the whole thread and flags
  any shifted `/page-k/` placed links.
* **URL history.** A page keeps every URL it has had. A move or a rename adds
  a URL and keeps the internal key, so history, links and ledger entries stay
  attached (gap 18).
* **Deletion.** A deleted forum page is marked deleted, not removed. Its text
  is removed at once, when the sync finds the deletion, under the privacy rules
  of part 13 (gap 71), which state the rule once for every part. Derived text
  (chunks, embeddings, entities, snippets) goes with it. Only the numbers stay
  as history (ADR-0029).
* **Time.** Every timestamp is stored in UTC as `timestamptz`. The
  site's time zone is a setting used only for display and for scheduling. Its
  default is the owner's local zone, chosen in the setup wizard (ADR-0029).

### Chunk size rule (ADR-0092, Gaps 136–137 / #40–#41)

Chunking splits a post at topic shifts (part 6) using the exact matching Qwen
BPE / ONNX WordPiece subword tokenizer in Java so token counts match model
containers with zero silent mid-sentence truncation. Four settings bound the
result:
* Daytime embedding window (`chunking.day_max_tokens`): default `1024` tokens
  (aligned to daytime `llm-embed` in part 34; long posts use overlapping daytime
  windows within `chunking.day_max_tokens` so zero text is silently truncated).
* Heavy-window late-chunking window (`chunking.max_tokens`): `8,000` tokens
  (executed exclusively inside `Heavy-Native-AI` for long posts exceeding
  `chunking.day_max_tokens`, ADR-0092).
* Target chunk (`chunking.target_tokens`): default 1,000 tokens (confirmed by
  the owner in ADR-0041).
* Minimum chunk (`chunking.min_tokens`): default 100 tokens (confirmed by the
  owner in ADR-0041). A piece below the minimum merges into its neighbor, and a
  whole post below the minimum is one chunk. Part 6 owns the splitting method
  (C20).

### XenForo 2.3 domain modeling extensions (Gaps 106–107, 117 / #10–#11, #21)

* **Thread types (`thread_type`):** Page records model XenForo 2.3 thread types
  (`discussion`, `question` with `solution_post_id` pairing Post #1 and the
  accepted solution reply as an authoritative Q&A unit, `article`, `poll`, and
  `suggestion` with vote counts).
* **Resource Manager pairing (`companion_thread_id`):** Each XenForo Resource
  Manager item explicitly links to its auto-created companion discussion thread
  so `C6` cannibalization checks treat them as intentional partners rather than
  competing duplicates.
* **Subforum & prefix eligibility:** Subforum node records carry owner-editable
  allow/deny lists and thread-prefix weights (for example prioritizing `[Guide]`
  and `[Solved]` while excluding Off-Topic, Announcements, Introductions, and
  Classifieds from internal link suggestions).

### Multi-site readiness (gap 67)

* Every table that holds site data has a non-null `site_id`.
* Every query runs inside a `ScopedValue` that carries `site_id` and the trace
  identifier (ADR-0025). The connection pool sets the value with
  `SET LOCAL` at the start of each transaction, and an RLS policy on every
  table compares `site_id` with that value.
* A job, an event and an MCP call carry `site_id`. A call without one is
  rejected, except for host-level tools such as health checks.
* Indexes in OpenSearch are named per site, so a site can be removed or
  re-indexed alone.
* Settings have a host level and a site level. Host settings (memory limits,
  drive paths) apply to all sites. Site settings can differ.
* Release 1 creates one site. Adding a second site is a settings action, and
  it needs no schema change.

### Glossary

The brief's glossary stays valid. This part adds terms used in the
specification.

* **Accepted link:** a suggestion that the owner accepted. It becomes a placed
  link when the add-on inserts it.
* **Anchor:** the words of the link, taken from the source sentence.
* **Champion and challenger:** the current production model and a candidate
  that competes to replace it.
* **Holdout:** pages kept untouched as controls (M4.10).
* **Lag window:** the recent days for which Search Console or GA4 data is not
  final (M1.9).
* **Placed link:** see above.
* **Profile:** a named group of settings, such as "balanced".
* **Provisional:** a number that sits inside the lag window and may change.
* **Reservation:** a lock on a topic or page so that two agents do not pick
  the same work (part 11).
* **Site:** one forum and its data.
* **Source post and destination page:** the post that gets a link, and the
  page that the link points to.
* **Suggestion:** a proposed link that waits for a decision.
* **Topic group:** see the entity table.

## Alternatives considered

* **One database per site.** Strong isolation, but it multiplies memory use on
  a 16 GB machine with a bounded memory cap (`resources.cap_gb`, part 34). Rejected in favor of RLS on one database.
* **Natural keys from XenForo only.** Simple, but a second site could collide,
  and a moved page would lose its history. Rejected.
* **A separate graph database.** Rejected by ADR-0010. The graph uses Apache
  AGE inside PostgreSQL.

## Cross-cutting concerns

* **Security.** RLS is on for every table (part 13). A missing `site_id` fails
  a Tier 2 test.
* **Privacy.** Deleted forum content is mirrored (part 13).
* **Testing.** Property tests check that two sites never see each other's
  rows.
* **Observability.** Every log line and trace carries `site_id`.
* **Rollout.** Release 1 ships with one site and the multi-site path tested.

## Open questions

Open questions: none. Resolved by ADR-0029.
