# XenForo add-on

Status: Approved by the owner on 2026-12-03 (ADR-0088, ADR-0091, ADR-0096)
Part: 10 of the Meanders specification
Related: [part 5](05-data-and-integrations.md),
[part 8](08-ranking-learning-evaluation.md), [part 13](13-security-and-privacy.md),
[part 22](22-operations-and-reliability.md),
[ADR-0004](../adr/0004-pull-based-forum-sync.md),
[ADR-0006](../adr/0006-meanders-never-publishes.md),
[handoff brief](../handoff-brief.md)

## Context

Meanders suggests internal links. The owner decides in the XenForo admin panel
(ACP). The add-on is the only PHP component. It receives suggestion batches,
shows them, applies accepted links to posts with a reversible edit record,
stores every decision and reports health. Under ADR-0091 it ships as part of
Release 1 (Stage B3/B4, part 33) alongside the full 700-method linking engine.

The forum server is outside the home network, and no inbound path to the Dell
exists (ADR-0004). So every call between the two goes from the Dell to the
forum. This shapes the whole design.

## Goals and non-goals

### Goals

1. Show each suggestion with enough context for a fast, safe decision.
2. Place an accepted link safely, reversibly and traceably.
3. Return every decision to Meanders as training data without an inbound path.
4. Show health in the ACP and to Meanders.
5. Meet the PHP quality gates of the brief.

### Non-goals

* Publishing articles (ADR-0006). The add-on changes posts only by placing
  accepted links.
* Placing links without the owner's decision. Auto-acceptance is not in scope.
* Supporting XenForo versions other than 2.3.14+ (certified via Safe Read-Only
  Mode + patch smoke harness, Gap 223 / #127) in Release 1 (ADR-0091). The
  compatibility panel reports the running version.

## Design

### Direction of calls

| Flow | Direction | Mechanism |
|---|---|---|
| Suggestion batch | Dell to forum | Meanders calls the add-on's push endpoint over HTTPS with a signed body |
| Decisions and feedback | Forum to Dell | Meanders polls the add-on's keyset-paginated feedback endpoint (`after_id`, `limit <= 500`, Gap 247) and acknowledges what it read |
| Health, status, & delta sync | Forum to Dell | Meanders polls the add-on's status endpoint, keyset-paginated `/reconcile` (`after_id`, `limit <= 500`), signed guest-scoped read-only post-edit delta endpoint (`XF\Visitor::with(0)`), and `xf_bb_code` custom-tag registry endpoint (Gap 247 / ADR-0097) |
| Forum content | Forum to Dell | Initial backfill via part 5 REST sync plus incremental edits/deletions via the signed guest-scoped delta endpoint |

The add-on never opens a connection to the Dell. If Meanders is offline,
decisions wait in the add-on's table until the next poll. The poll interval
is `addon.poll.interval_minutes`, default 5 (confirmed by the owner in ADR-0041).

### Signing and replay protection (part 22 item 10, Gap 253 / ADR-0097)

* Every request from Meanders is signed with Ed25519 over the canonical tuple
  `METHOD || "\n" || PATH_AND_SORTED_QUERY || "\n" || PROTOCOL_VERSION || "\n"
  || TIMESTAMP || "\n" || NONCE || "\n" || SHA256(php://input)` (using exact
  raw HTTP body bytes `php://input`, never reconstructed parsed arrays, Gap 187
  / #91, Gap 253) with one global nonce table shared across all add-on
  endpoints so empty-body `GET` or query-driven requests cannot be replayed or
  downgraded across endpoints. The Dell holds the signing key in encrypted
  settings and the forum holds only verification keys. The add-on installer
  runs a preflight check verifying PHP's `ext-sodium` extension is enabled
  before activation.
* Composer sets `config.platform.php` to `{FORUM_ROOT}`'s minimum live PHP
  version alongside local PHP 8.5+ gates (Gap 208 / #112), and Java (`bridge`)
  and PHP (`xenforo/`) share golden cross-language test vectors in
  `contracts/xenforo/vectors.json` covering emojis, CJK text, `\r\n`, nested
  BBCode, SHA-256 hashes, and Ed25519 signatures (Gap 209 / #113).
* The add-on rejects a request with a bad signature, an old timestamp (window
  is the setting `addon.request.timestamp_window_minutes`, default five minutes) or a reused nonce. Nonces are stored for
  the window.
* Bodies have a size limit, `addon.request.max_body_kib`, default 1,024
  (confirmed by the owner in ADR-0041). Endpoints are rate limited per endpoint,
  `addon.request.max_per_minute`, default 60 (confirmed by the owner in ADR-0041).
  The nonce window is the timestamp window.
* Keys rotate on a schedule or on demand. The add-on holds the current and the
  previous verification key during a rotation.

### Suggestion batch

A batch holds suggestions. Each has:

* a suggestion id and the model and settings version,
* the source post id, its revision and the SHA-256 of the exact text the link
  was chosen for,
* the sentence, the anchor with its **exact UTF-8 byte range after `\n` line-ending
  normalization** (verified on both Java and PHP by exact anchor-text match so
  emojis/accents never drift, Gap 98 / #2), and the clean destination page and
  URL (never carrying `?meanders=` query parameters, Gap 97 / #1),
* the relevance score, the "why" signals from L20, and a 3-line summary snippet
  of the destination,
* an expiry time.

The add-on stores each suggestion once, keyed by its suggestion id. A resent
batch that holds a stored id keeps the stored copy and its decision, and the
resend carries a fresh nonce and timestamp (part 26). A cursor-paginated
`/reconcile` endpoint (`after_id`, `limit <= 500`, staying well inside
`addon.request.max_body_kib` and `integration.http.read_timeout_ms`, Gap 247 /
ADR-0097) supports post-restore Dell <-> `{FORUM_ROOT}` placed-link
reconciliation (Runbook 4, Gap 173 / #77).

### ACP list

For each pending suggestion the ACP shows the source post snippet with the
anchor highlighted in its sentence side-by-side with the destination title and
3-line summary, the score, the "why" signals, and an optional admin-only local
deep link built from a configurable local dashboard base URL setting (never
hardcoded and never exposed to public visitors, Gap 200 / #104). The owner can accept, reject with a reason
code from a fixed list, or edit the anchor within the sentence using optional
keyboard shortcuts (`J`/`K` next/previous, `A` accept, `1`–`8` reject reason,
Gap 199 / #103) paired with a WCAG 2.2 SC 2.1.4 disable/remap preference and
automatic suppression whenever focus sits inside a text input/textarea
(Gap 248 / ADR-0097) while keeping 100% individual human approval. Every status
badge uses a distinct icon shape (`✓` circle, `!` triangle, `✕` octagon) plus
text label alongside color (WCAG 1.4.1, Gap 206 / #110). The list is
filterable, sortable and paginated, supports keyboard use and meets the
XenForo admin accessibility conventions. Every template and control that the
add-on adds meets WCAG 2.2 AA. The XenForo admin shell, navigation and
standard form controls belong to the framework, are outside this requirement
and are not changed by the add-on. The pass condition is an automated
accessibility check plus a keyboard-only run of the add-on's own pages with no
serious findings.

Reject reason codes (a fixed list of eight, versioned): off topic, anchor
wrong, source wrong, destination wrong, too many links here, already linked
elsewhere, content policy, and other with a short note. The list is complete
for the first release and grows only by a versioned change. The note is at
most `addon.reject.note_max_chars` characters, default 200 (proposed, owner to
confirm). "Other" needs a note.

### Placing a link

On accept, the add-on:

1. Re-reads the post and verifies `$post->message_state === 'visible'`,
   `$thread->discussion_state === 'visible'`, and guest `canView()` on both
   source and destination (Gap 255 / ADR-0097). If the revision, visibility, or
   text hash differs from the batch, the suggestion is stale and is refused
   with a stable code. It is never applied (part 22 item 10). If `XF::$versionId`
   exceeds the certified minor/major version line, the add-on enters **Safe
   Read-Only Mode** and also bypasses front-end `XFCP_Html` class extensions
   and template hooks automatically so a XenForo `2.3 -> 2.4` signature change
   can never throw fatal PHP errors on live forum pages (Gap 223, Gap 255).
2. Normalizes line endings to `\n`, verifies the UTF-8 byte offsets against the
   exact anchor text (Gap 98 / #2), rejects candidate anchors containing literal
   `[` or `]` characters (never using nonexistent BBCode backslash escaping,
   Gap 245), pre-checks `messageMaxLength` and forum max-link limits (Gap 255),
   and refuses if the range sits inside a quote, code block, signature,
   `[HEADING]`, `[IMG]`, `[MEDIA]`, `[EMAIL]`, `[PLAIN]`, `[SPOILER]`,
   `[ISPOILER]`, `[USER=...]`, `[ATTACH]`, `[TABLE]` header, `[HIDE]`, any
   synced custom `xf_bb_code` tag with `plain_children`/`disable_autolink`, near
   an unclosed BBCode tag (Gaps 104–105, Gap 255), or if the post already links
   to the destination or became a self-link after a thread split/move (Gap 101).
3. Inserts the link as clean BBCode `[URL="https://..."]anchor[/URL]` with no
   query-string tracking parameters (Gap 97 / #1) through `XF\Service\Post\Editor`
   with `$editor->setIsAutomated()`, `$editor->setSendAlert(false)`, and
   `$editor->logEdit(false)` (preserving original `last_edit_date` and avoiding
   alert spam on both normal and locked/archived threads, Gap 109, Gap 255), and
   explicitly invalidates `XF\BbCode\RenderCache` (`xf_bb_code_parse_cache`),
   `XF\Search\Search` index, and Guest `XF\PageCache` on every place, revert,
   or unwrap so visitors never see stale cached HTML (Gap 255).
4. Attaches clean `data-meanders-*` attributes at HTML render time (below) by
   matching the add-on's `APPLIED` link records on `(post_id, canonical_url,
   normalized_plain_anchor_tokens, occurrence_index)` so formatting tags
   (`[B]`/`[COLOR]`) inside an anchor or multiple links never mis-tag unrelated
   links (Gap 255).
5. Writes a reversible edit record: the old text, the new text, the editor, the
   time and the suggestion id. "Revert" restores the exact snapshot when the
   post is untouched; when the author edited the post after placement, **surgical
   unwrap** strips only `[URL="..."]` and `[/URL]` around that specific anchor
   while preserving later author edits (Gap 102 / #6). An owner-approved
   **in-place target URL update** swaps old 301-redirected slugs for the new
   direct URL without losing the anchor (Gap 125 / #29), and a **bulk unwrap
   all placed links** retirement tool allows clean add-on uninstall (Gap 103 /
   #7); both bulk operations run strictly via resumable XenForo
   `XF\Job\AbstractJob` steps (`<= 50` posts/step, idempotent per-record status,
   Gap 247 / ADR-0097) so shared-host PHP `max_execution_time` and
   `memory_limit` are never exceeded.
6. Stores the decision and queues it for Meanders.

Any change to the anchor, target or post after approval invalidates the
approval.

### GA4 tagging convention (clean URLs + `data-*` listener, Gaps 97, 132, 255–256)

Placed `<a href="...">` URLs remain **100% clean canonical URLs**, never
appending `?meanders=...` query strings that create duplicate crawlable URLs for
Googlebot (Gap 97 / #1). Instead, the add-on renders invisible HTML attributes
(`data-meanders-id`, `data-meanders-model`) on placed `<a>` elements and ships
its click listener as a compiled static `<xf:js>` `XF.Element.register` asset
with `data-cfasync="false"` (compatible with strict CSP nonces, Cloudflare
Rocket Loader, and third-party styles; Gap 255 / ADR-0097). The listener handles
both `click` and `auxclick` (middle/Ctrl-click), requires
`event.isTrusted && !navigator.webdriver && !document.prerendering` (filtering
`Speculation Rules` prerenders and headless scrapers, Gap 256), suppresses
events client-side for logged-in staff/moderators/administrators cleanly with
Guest Page Caching (`XF.config.userId` + uncached staff flag, Gap 132, Gap 255),
fires GA4 via `gtag(..., { transport_type: 'beacon' })`, `dataLayer`, or
`zaraz.track` (surviving navigation aborts), and optionally records an anonymous
zero-PII first-party `sendBeacon` aggregate click counter polled via `/feedback`
whenever GA4 `(other)` thresholding hides long-tail `suggestion_id` rows
(Gap 256). The convention never carries personal data and is versioned in the
repository.

### Decisions and feedback

The add-on stores each decision with the suggestion id, the decision, the
reason code, the final anchor, the time, the XenForo user id of the decider and
the add-on version. Meanders polls, stores the decision as a label of the
highest rank (part 8) and acknowledges. Unacknowledged decisions stay.

### Health panel

An ACP page and a dashboard widget show, in green, amber or red. The state
is the worst of these rules, with times in poll intervals (`addon.health.*`,
defaults confirmed by the owner in ADR-0041):

* **Green.** The last successful poll is at most 2 intervals old (`addon.health.green_max_intervals`), no signature
  check failed in the last hour, and no error was recorded in the last hour (`addon.health.error_window_minutes`).
* **Amber.** The last successful poll is more than 2 and at most 6 intervals
  old (`addon.health.amber_max_intervals`), or a signature check or an error occurred in the last hour.
* **Red.** The last successful poll is more than 6 intervals old, a
  compatibility check fails, or the cron jobs have not run for 1 hour (`addon.health.cron_stale_minutes`).

The panel shows:

* connection to Meanders: last poll, last push, signature checks that failed,
  versions,
* pending suggestions and pending feedback,
* recent errors,
* compatibility: XenForo, PHP and add-on versions,
* cron and job status.

The status endpoint returns the same data, so Meanders can show it too and
alert on it.

### Data and privacy

* The add-on stores suggestions, decisions and edit records in its own
  tables, with an uninstall option that keeps or removes them.
* Suggestions contain only public post text.
* The decider's XenForo id is kept for audit. It is removed under a deletion
  request (part 13).
* Posts with restricted permissions are never suggestions (part 5).

### Test forum

A password-protected XenForo 2.3.14 test installation runs on the Dell in the
`testing` profile (part 4), with PHP 8.x, MariaDB and nginx, development mode
and an anonymized copy of the forum database. It is reachable only from the
home network and only by the owner and staff, which the XenForo licence
allows for one test installation. Anonymization removes personal data and the
real domain, and it is refreshed on a schedule (gap 52, part 14).

### Quality gates for PHP

PHPStan at the maximum level, Psalm taint analysis, PHP_CodeSniffer (PSR-12
plus XenForo conventions), PHP-CS-Fixer, Deptrac, PHPMD, PHPUnit with PCOV,
Infection, `composer audit`, Roave Security Advisories, Rector and template
escaping checks. Playwright end-to-end tests run against the test forum,
including a stale post, a quote block, a signature, a revert and an offline
Meanders.

### Packaging

The add-on builds with Composer and XenForo's add-on tooling into a signed
archive. The owner installs it through the ACP. Part 16 covers signing and
provenance.

### Interleaving session pass-through (ADR-0057)

* When `ranking.interleaving_eval` is enabled, the add-on renders interleaved
  link suggestions identically to standard suggestions in the ACP review queue
  (blind to team assignment), stores `interleaving_session_id` on each decision
  record, and returns it in the polled feedback endpoint response (ADR-0004)
  for server-side attribution in `ranking` (part 8).

## Alternatives considered

* **Webhooks from the add-on to the Dell.** Needs an inbound path. Rejected by
  ADR-0004.
* **Placing links through the XenForo REST API.** Possible, but the add-on
  keeps a reversible record and checks quotes and signatures from inside the
  framework. Direct post editing from Meanders would break "never publish".
* **Auto-accept above a score.** Not in scope. A later ADR could add it with
  its own guardrails.

## Cross-cutting concerns

* **Security.** Signed requests, nonce store, size and rate limits, permission
  checks on every ACP action and CSRF tokens on every form (XenForo's own).
* **Privacy.** See above and part 13.
* **Testing.** Negative tests: a one-character edit, a swapped target, a changed
  anchor, an expired batch and a replayed batch are all rejected.
* **Observability.** The health panel and metrics from the Meanders side:
  push success, poll lag, acceptance rate and error codes.
* **Rollout.** Release 1 (Stage B3/B4, ADR-0089, ADR-0091), kept behind a
  feature flag while under development and verified on the test forum before
  live forum installation.

## Open questions

Open questions: none. Resolved by ADR-0029. The accepted recommendations are in
the design: the signing algorithm is Ed25519 (Signing and replay protection),
the reject reason list starts as stated and grows by a versioned change (ACP
list), and the poll interval is a setting (Direction of calls).
