# Data and integrations

Status: Approved by the owner on 2026-12-03 (ADR-0096)
Part: 5 of the Meanders specification
Related: [part 2](02-domain-model-and-glossary.md),
[part 3](03-architecture.md), [part 21](21-search-model.md),
[part 22](22-operations-and-reliability.md),
[ADR-0004](../adr/0004-pull-based-forum-sync.md),
[ADR-0005](../adr/0005-no-dataforseo-in-meanders.md),
[ADR-0018](../adr/0018-search-model-module.md),
[ADR-0020](../adr/0020-search-model-decisions.md),
[ADR-0025](../adr/0025-enterprise-spring-apache-and-java-additions.md),
[handoff brief](../handoff-brief.md)

## Context

Meanders learns only from data it has recorded. This part specifies how data
comes in: Google Search Console and GA4, Bing, PageSpeed Insights and CrUX, the
Google Search Status feed, the XenForo forum, and the old ledger. It covers
OAuth for a server on a home network, quotas, source limits, XenForo edge
cases, the plugin switch-over, and retention. It covers gaps 15 to 19, 21 and
22, and 71 for ingestion. Gaps 20 and 54 (DataForSEO) are withdrawn
(ADR-0005).

Numbers about outside services (quotas, row caps, token lifetimes) change. This
part states the design and names each number as a setting that the build
verifies against the provider's current documentation (rule: nothing is
hardcoded).

## Goals and non-goals

### Goals

1. Record every data source from day one and keep the history that the
   models need (ADR-0020 item 5).
2. Never lose data to a quota, an expired token or a restart.
3. Keep every outside call bounded by a timeout, a retry class and a rate
   limit.
4. Never open an inbound port (ADR-0004).

### Non-goals

* Reading search volume or keyword difficulty from any source (ADR-0005).
* Publishing to the forum. The XenForo API is used to read (ADR-0006). The
  add-on changes posts only by placing accepted links (part 10).

## Design

### Common ingestion rules

* Each source is a Spring `RestClient` with an `@HttpExchange` interface
  (ADR-0025), a timeout, a retry class and a circuit breaker.
* Each source has a **rate limiter** that reads its quota from settings and
  shares the quota fairly between live and backfill work (part 22 item 4).
* Each pull is a Temporal schedule that runs a workflow. The workflow calls
  activities that write rows in one transaction with a watermark. Watermarks
  advance only over a contiguous, acknowledged range (part 22 item 9). A range is
  acknowledged when the transaction that wrote it has committed and the stored
  row count and source revisions match what the source returned for that range.
  A gap, a failed commit or a mismatch leaves the watermark where it was.
* Every raw response is validated against a schema. A response that fails
  validation is stored as a rejected record with the reason, and raises an
  incident. It never enters the feature tables.
* Parsers of outside data have fuzz targets (gap 81, part 15).
* Every row carries `site_id`, the source, the fetch time and the source
  revision, so data lineage is available for every dashboard number (gap 59).

### Google OAuth on a home network (gap 15)

* **Flow.** Meanders uses the OAuth 2.0 authorization-code flow with a loopback
  redirect, through Spring Security OAuth2 Client (ADR-0025). Google does not
  accept a plain-HTTP redirect to a home-network address, and its device flow
  does not cover the Search Console and GA4 scopes. The owner therefore starts
  the connection from a browser on the Dell, or from the Windows PC through an
  SSH port forward, and the redirect goes to `localhost`. The first-run wizard
  (part 12) shows the exact steps and checks the result. The wizard registers the loopback redirect with the scheme and port that the Google client type requires, and the private-authority certificate of part 13 lists `localhost` as a name, so the redirect works over TLS.
* **Scopes.** Read-only scopes only: Search Console read and GA4 read. No write
  scope is requested.
* **Client type.** The owner creates the Google Cloud project and OAuth client.
  The wizard explains the steps. The project is set to production status, as a
  project left in test status issues refresh tokens that expire after a short
  time, which would break unattended runs. For one owner, the unverified-app
  warning is acceptable (ADR-0029).
* **Storage.** Refresh tokens are stored encrypted in the `security` schema,
  with the key held in the encrypted settings (part 13). Access tokens live only
  in memory.
* **Refresh.** Tokens refresh before they expire. A refresh failure retries with
  the retry classes of part 22.
* **Revoked or expired access.** An `invalid_grant` answer pauses that source
  only, raises a high-severity incident, shows "Reconnect Google" in the
  dashboard and sends a notification. Pulls resume from the last watermark
  after reconnection. The lag window and the Search Console 16-month limit make
  a long outage costly, so the incident shows how many days of history are at
  risk. Search Console serves only 16 months, so history older than that
  can never be restored by a backfill, and a pull outage longer than the lag
  window plus the provider's history limit loses data for good. Meanders keeps
  everything it has pulled (see Retention).
* **Multiple properties.** One connection can hold several Search Console
  properties and GA4 properties. Each belongs to a site (part 2).

### Search Console (gaps 16 and 17)

* **Backfill.** On first connection the module backfills as far as Search
  Console allows (16 months) in date slices, newest first, at a rate that
  leaves room for live pulls.
* **Daily pull & `dataState` (Gap 256 / ADR-0097).** A daily schedule pulls
  settled data outside the lag window (`dataState: "final"`, lag setting in
  part 9, M1.9) and explicitly passes `dataState: "all"` when pulling
  provisional lag-window days (`provisional` flag, replaced when final).
* **Dimensions, row caps & sub-partitioning (Gap 17, Gap 256 / ADR-0097).**
  Pulls split into three bounded query sets: `[date, page]`,
  `[date, page, query]` (without `country`/`device`), and property-level
  `[date, country, device]`, never multiplying all 5 dimensions into one
  request. The module pages through results, records how many rows it received
  against the cap, and raises a warning when the cap is reached; both the
  per-request page size (starting value `25,000`) and daily row cap (starting
  value `50,000`) are settings that the build verifies against Google's current
  documentation. Whenever any pull reaches a cap, the adapter automatically
  sub-partitions by `dimensionFilterGroups` URL-prefix/node slices and records
  any remaining truncation warning.
* **Anonymized queries & strict denominator separation (Gap 130 / #34).** Search Console hides rare queries. Totals at page
  level include them, and query-level rows do not. The module stores page-level
  totals and `(page, query)` rows in separate monthly partitioned tables (part 32)
  with non-mixable schemas so dashboards and models never double-count or produce
  impossible ratios, and the dashboard shows the share of clicks without a query.
* **URL Inspection API & XML sitemap verification (Gaps 122, 124 / #26, #28).**
  The Search Console adapter also calls the free Google Search Console URL
  Inspection API (within the 2,000 URLs/day property quota) on zero-impression
  and newly published ledger pages to distinguish `Discovered - currently not
  indexed` (prioritize internal links) from `Crawled - currently not indexed`
  (content quality review) and canonical overrides. A scheduled check fetches
  `{FORUM_ROOT}/sitemap.xml` (and sitemap index children) to verify published
  ledger URLs appear with accurate `lastmod` timestamps.
* **Quotas.** The module reads the published quota limits into settings and
  counts its own calls. It backs off before a limit and never retries a quota
  error immediately.
* **Bulk export option.** Search Console can export to BigQuery. Meanders does
  not use it, because it needs a Google Cloud billing account and a cloud
  store, which breaks the home-network goal. A later ADR could revisit this.

### GA4

* The module uses the GA4 Data API with a rate limiter that follows the API's
  token-based quota, which is a setting.
* It pulls engagement rate, engaged time, pages per session and the custom event
  for clicks on placed links (the clean `data-meanders-*` tagging convention
  defined in part 10, ADR-0091, ADR-0096).
* Data inside the lag window (a setting per source, default 3 days for Search Console (the setting of part 9) and 2 days for GA4 (`guard.fresh.ga4_lag_days`), M1.9, confirmed by the owner in ADR-0041) is provisional.
* Sampling, Google Signals thresholding, and `(other)` row grouping
  (`dataLossFromOtherRowGrouping`) can hide long-tail `suggestion_id` rows; the
  module inspects GA4 response metadata, flags affected numbers, and pairs GA4
  click attribution with an optional anonymous zero-PII first-party aggregate
  click counter on the XenForo add-on (polled via `/feedback`, part 10, Gap 256
  / ADR-0097).
* **GA4 / GSC organic capture ratio (Gap 131 / #35, Gap 256 / ADR-0097):**
  Because GA4 misses ad-blocker and Consent Mode v2 / Safari ITP traffic that
  Search Console captures server-side, the module computes the rolling
  per-cluster capture ratio strictly on `google / organic` GA4 sessions divided
  by GSC clicks (excluding returning logged-in forum traffic) so privacy-heavy
  topic clusters are calibrated honestly instead of penalized.

### Bing, PageSpeed Insights, CrUX and the update feed

* **Bing Webmaster API.** Pulled like Search Console, with its own limits and
  history length verified at build. Bing data is a separate source in the
  search model (ADR-0018) and serves as a cross-engine control baseline during
  Google Core Updates (part 21, Gap 128 / #32).
* **PageSpeed Insights and CrUX (Gap 135 / #39).** Pulled for a bounded list of
  pages (the most important by traffic, plus samples), within the quota
  settings. Results are stored with the date and the form factor. When CrUX
  returns `NoFieldData` on long-tail threads, Meanders falls back to
  template-grouped origin/template CrUX percentiles combined with per-thread
  rendered payload weight (embeds, image count, post count).
* **Optional sanitized web-server access-log importer (Gap 133 / #37).** An
  optional IP-stripped Nginx/Apache access-log importer verifies Googlebot and
  Bingbot hits against published crawler IP ranges / reverse-DNS
  (`googlebot.com` / `search.msn.com`) to measure true per-thread crawl budget
  and spot crawl-trap URLs without storing visitor IP addresses.
* **Staggered reconnect ramp-up & sanctioned WAF handling (Gaps 179, 186 /
  #83, #90).** After a multi-hour home-ISP outage, connectors wake through a
  staggered jittered queue rather than a thundering-herd burst. If
  `{FORUM_ROOT}` sits behind Cloudflare or a WAF that challenges home ISP IPs,
  connectors never solve or bypass anti-bot challenges; they emit
  `IntegrationError.BlockedByWaf` and rely on a sanctioned owner-configured WAF
  rule (mTLS client certificate or verified secret skip header on `/api/` and
  add-on paths).
* **Google Search Status feed.** Polled daily. The three-state rule and the
  text patterns for pre-announced, rolling out and complete updates are in
  part 21. The tests here use recorded feed fixtures, one for each of the three
  states and one with no match, and check each against the part 21 patterns. Manual entry is the fallback (M1.4).

### XenForo sync (gaps 18 and 19)

**Pull, not push (ADR-0004).** Meanders polls the XenForo REST API on a
schedule using change timestamps, and runs a periodic catch-up. No inbound port
is opened and no webhook is needed. Webhooks would be considered only through a
new ADR that approves a safe relay.

* **API access & guest-only visibility enforcement (Gap 108 / #12, Gap 247 /
  ADR-0097).** Because stock XenForo 2.3 regular user API keys ignore
  `XF-Api-User: 0` (only Super User keys honor it), Meanders binds sync to a
  dedicated zero-privilege guest-equivalent forum user API key (failing closed
  at the XenForo permission layer), or verifies a scope-locked Super User key
  with `XF-Api-User: 0` at startup against a negative private-node canary test,
  asserting `message_state = visible`, `discussion_state = visible`, and public
  node access on every item. The add-on's own endpoints (part 10) use a separate
  Ed25519-signed channel.
* **Initial import & backfill-completeness gate (Gap 121 / #25).** A backfill
  workflow walks forums, threads, posts, post reaction/upvote counts
  (Gap 120 / #24), attachment/PDF/image-alt/unfurl metadata (Gap 110 / #14),
  and resources in pages, newest first for fast value, with checkpoints and
  Temporal `ContinueAsNew` boundaries (part 26). Until backfill completeness
  reaches `100%`, `ledger.check_duplicate` and planning tools refuse or emit a
  blocking incomplete-archive warning. It respects a request rate setting, can
  pause and resume, and is idempotent keyed by XenForo identifiers.
* **Incremental sync via signed add-on delta endpoint & forgiving BBCode
  parsing (Gap 105 / #9, Gap 247 / ADR-0097).** Because stock XenForo 2.3 REST
  has no global `/api/posts` listing or `last_edit_date` filter on
  `/api/threads`, incremental sync (default every few minutes) polls the
  Meanders add-on's signed, keyset-paginated read-only delta endpoint (strictly
  filtered under `XF\Visitor::with(0)` guest permissions) returning
  `(post_id, thread_id, last_edit_date, message_state, discussion_state,
  node_id, solution_post_id, deletion_log)` plus the `xf_bb_code` custom-tag
  registry (part 10). A catch-up job (default daily) reconciles watermarks and
  recomputes `(post_id -> page_number)` across any thread touched by post
  deletes, splits, or merges (Gap 246). The BBCode parser mirrors XenForo's
  forgiving unclosed/misnested tag rules without crashing sync and marks spans
  near unclosed tags ineligible for link placement.
* **Edits & placed-link context-rot detection (Gap 228 / #132).** An edited
  post creates a new revision. The embedding and link-graph edges update from
  the revision. Every `APPLIED` placed link on that post is re-verified:
  manually deleted links transition to `REMOVED_BY_AUTHOR` and heavily
  rewritten host sentences flag for owner review.
* **Moves, moderator merges, and thread splits (Gaps 100–101 / #4–#5).** A
  moved thread keeps its internal key and gains a new URL. When a thread
  vanishes from the API list, reconciliation checks HTTP 301 destination before
  marking deleted: a moderator merge into Thread B transfers URL history,
  metrics, and placed-link records to Thread B instead of falsely purging it.
  When posts split into a new thread or move into Thread B, parent thread URLs
  update cleanly and any placed link that became a self-link is immediately
  flagged for removal.
* **Deletions.** The API does not announce deletions, so reconciliation finds
  items that no longer exist. A deleted page is marked deleted, its text and
  derived text data are removed at once, when the sync or the catch-up finds the deletion, under the
  deletion rule of part 13 (gap 71), which the retention rules below repeat, and links
  pointing to it appear in the dashboard as broken.
* **Permissions (Gap 108 / #12, Gap 247 / ADR-0097).** Meanders enforces
  guest-only context via the dedicated zero-privilege guest-equivalent forum
  user API key or a startup canary-verified Super User key with
  `XF-Api-User: 0`, asserting `message_state = visible`,
  `discussion_state = visible`, and public node access on every item, and treats
  only content visible to a logged-out visitor as indexable and linkable.
  Restricted or members-only content is never fetched or stored; if a previously
  public page becomes restricted, reconciliation purges its text and derived
  artifacts and records a privacy tombstone identically to a deletion (part 13).
* **Unavailable forum.** If the forum is unreachable or returns errors, the
  sync backs off with its retry class and the dashboard shows the last
  successful sync. Stored data stays usable.
* **Authenticity.** Responses are checked against the expected host with normal
  certificate validation. Pinning a certificate is an optional setting, off by default, because
  renewals would break the sync (ADR-0029). The forum host name is a setting and is
  never written to the repository (ADR-0019).

### Wikidata lookups (Gap 114 / #18)

Entity linking (part 6) sends only extracted entity strings — never post text,
and only after passing the ADR-0019 privacy blocklist AND appearing across at
least `wikidata.min_distinct_threads` distinct threads (default 3, filtering out
rare member nicknames, local shop names, and site clues) — to Wikidata lookups,
which run overnight with a cache. It is a source with its own rate limit and
timeout, and it is optional: a local subset works without it.

### Own forum crawl (Gaps 112, 123, 129, 134, 191 / #16, #27, #33, #38, #95)

Page text for the search model comes from the API when it gives rendered
content, and from a crawl of the public page where it does not. The crawl is
logged out, polite (a rate setting and the concurrency `crawl.concurrency`, one
by default), pins DNS per hop blocking all RFC-1918/loopback/link-local SSRF
redirects (part 13), and is limited to the forum path. During crawl, Meanders:
* Separates in-post `<article class="message-body">` links from template
  boilerplate (navigation, breadcrumbs, footers, member profiles, and "Similar
  threads" widgets) so `linkgraph` PageRank and `L11` pacing count real
  editorial links only (Gap 112 / #16).
* Checks `<meta name="robots" content="noindex">`, `X-Robots-Tag`, and
  `robots.txt` eligibility before any page can receive internal links
  (Gap 123 / #27).
* Parses and validates `<script type="application/ld+json">` Schema.org blocks
  (`DiscussionForumPosting`, `QAPage`, `Article`) and alerts on broken JSON-LD
  (Gap 129 / #33).
* Compares live `<link rel="canonical">` against Meanders' computed
  `CanonicalUrl` and flags canonical mismatches (Gap 134 / #38).
Rendering with a browser runs only for pages that need it and only in the crawl
container. Text older than 90 days is reduced to a hash and diffs (ADR-0020).

### Ledger migration and plugin switch-over (gap 21)

1. **Read-only export.** The owner exports the Claude Sheet ledger (the three
   sheets Ledger, Pages and Groups) as files. Agents never edit the live ledger
   (rule 6).
2. **Import.** A migration job reads the files, maps columns to the ledger
   schema (part 9). Each row of the Groups sheet becomes one topic group of part
   2, and part 9 holds the column mapping, validates each row, and writes a report of rows that fail.
   It is repeatable and keyed by the sheet row identity, so a second run does
   not duplicate.
3. **Parallel run.** For a trial period (`migration.parallel_run_weeks`, default two weeks) the plugin
   keeps its Sheet and Meanders keeps its ledger from the same decisions. The
   dashboard compares the two and lists differences.
4. **Switch-over.** When the comparison is clean, the owner updates the plugin
   to use the MCP tools for candidates, duplicate checks and the ledger
   (part 11). The Sheet becomes read-only history.
5. **Rollback.** Until the owner retires the Sheet, the plugin can return to it,
   and Meanders exports its ledger back to the Sheet format.

### Retention and pruning (gap 22)

The retention rules come from ADR-0020 item 5 and apply to every table:

| Data | Kept |
|---|---|
| Search Console, GA4 and Bing history, computed features | Forever |
| Rendered page text | 90 days (`retention.rendered_text_days`), then a hash and diffs |
| Decisions, ledger entries, audit events | Forever (audit has a setting for archive tier, never deletion) |
| Rejected raw records | 30 days (`retention.rejected_raw_days`), a setting |
| Logs and traces | Structured logs in 24/7 `loki` (`logs.retention_days`, part 14; `logs.retention_size_gb`, part 4) and traces in 24/7 `tempo` (`traces.retention_days`, `traces.retention_size_gb`, part 4; ADR-0093) |
| Text and derived text data of deleted forum content | Removed at once when the sync finds the deletion. Aggregate numbers stay (part 13, gap 71) |
| Test resources | Seven days, labeled only (ADR-0011) |

A pruning job runs weekly. It reports what it removed and never removes more
than a bounded share in one run, so a settings mistake cannot erase data at
once. Deleted-forum-content rules are in part 13 (gap 71).

### Open import and export (gap 70)

Data is not locked in. Every module that owns data offers an export job
through the documented API and the MCP tools:

* **Parquet** (with Apache Arrow, ADR-0025) for large typed tables such as
  history, features and labels. It is the default for agents and analysis.
* **CSV** for tables that a person opens in a spreadsheet, with a header row,
  UTF-8 and ISO 8601 times.
* **JSON** for settings, ledger entries, registry records and API objects, with
  schemas published in `contracts/`.

Exports run as jobs with progress, are limited to one site, honor permission
classes and the deletion tombstones, and write to a folder on the data drive
that the owner can download from. Imports take the same formats, validate every
row against the schema and write a report of rejected rows. An import never
overwrites without a dry run and a version record. Exports of personal data
follow part 13.

### Index generations

The text and metadata in OpenSearch are a projection from PostgreSQL. A rebuild
creates a new generation, validates counts and revisions, and switches a read
alias, as part 22 item 9 specifies. Vectors exist only in OpenSearch
(ADR-0009), so the vector copy is part of backups (part 4).

## Alternatives considered

* **Webhooks from the forum.** Lower delay, but they need an inbound path
  (ADR-0004).
* **Search Console bulk export to BigQuery.** Complete data, but it needs a
  cloud account and breaks the home-network goal.
* **Third-party connector for Search Console.** The plugin uses Windsor.ai with
  a 28-day trial history. Meanders uses the API directly and keeps history
  forever.
* **Device-flow OAuth.** Not available for these scopes.

## Cross-cutting concerns

* **Security.** Read-only scopes, encrypted tokens, SSRF checks on any URL that
  agents submit (part 13).
* **Privacy.** No query is joined to a person. Search Console data is
  aggregate. Forum user names are stored only as far as the add-on and the
  link rules need.
* **Testing.** Contract tests with recorded provider responses, WireMock
  fault cases (quota, revoked token, partial page), fuzz targets for parsers,
  and a replay test for the sync workflows.
* **Observability.** Each source reports last success, lag, rows received
  against caps, quota used and incidents.
* **Rollout.** Release 1 (Stage B2, ADR-0089, ADR-0091) builds all sources.
  Each source stays behind a development flag until it passes its contract
  tests.

## Open questions

Open questions: none. Resolved by ADR-0029: the production-status Google Cloud
project, a two-week parallel run, a crawl only where the API lacks rendered
text, and no certificate pinning by default.
