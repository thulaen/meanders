# XenForo add-on

Status: Approved by the owner on 2026-12-02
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
stores every decision and reports health. It belongs to phase 2 (part 1), but
its tagging convention is defined in phase 1.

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
* Supporting XenForo versions other than 2.3.14 in phase 2, which ships as
  Release 2 (part 1). The compatibility panel reports the running version.

## Design

### Direction of calls

| Flow | Direction | Mechanism |
|---|---|---|
| Suggestion batch | Dell to forum | Meanders calls the add-on's push endpoint over HTTPS with a signed body |
| Decisions and feedback | Forum to Dell | Meanders polls the add-on's feedback endpoint and acknowledges what it read |
| Health and status | Forum to Dell | Meanders polls the add-on's status endpoint |
| Forum content | Forum to Dell | The normal sync of part 5 |

The add-on never opens a connection to the Dell. If Meanders is offline,
decisions wait in the add-on's table until the next poll. The poll interval
is `addon.poll.interval_minutes`, default 5 (confirmed by the owner in ADR-0041).

### Signing and replay protection (part 22 item 10)

* Every request from Meanders is signed with Ed25519. The Dell holds the
  signing key in encrypted settings and the forum holds only a verification
  key. The signature covers the body, a timestamp and a nonce.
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
* the sentence, the anchor with its character range, and the destination page
  and URL (with the GA4 tag the add-on will add),
* the relevance score, the "why" signals from L20, and a snippet of the
  destination,
* an expiry time.

The add-on stores each suggestion once, keyed by its suggestion id. A resent
batch that holds a stored id keeps the stored copy and its decision, and the
resend carries a fresh nonce and timestamp (part 26).

### ACP list

For each pending suggestion the ACP shows the source post snippet with the
anchor highlighted in its sentence, the destination title and snippet, the
score and the "why" signals. The owner can accept, reject with a reason code
from a fixed list, or edit the anchor within the sentence. The list is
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

1. Re-reads the post. If the revision or the text hash differs from the batch,
   the suggestion is stale and is refused with a stable code. It is never
   applied (part 22 item 10).
2. Locates the anchor range in the post's BBCode. It refuses if the range sits
   inside a quote, a code block or the signature, or if the post already links
   to the destination.
3. Inserts the link as BBCode with the owner's accepted anchor.
4. Adds the GA4 tracking tag (below).
5. Writes a reversible edit record: the old text, the new text, the editor, the
   time and the suggestion id. A "Revert" action restores the old text if the
   post has not changed since.
6. Stores the decision and queues it for Meanders.

Any change to the anchor, target or post after approval invalidates the
approval.

### GA4 tagging convention

Every placed link carries parameters that GA4 records as a custom event on
click: a link type of `meanders`, the suggestion id and the model version. The
convention is defined in phase 1 so that GA4 history starts with the first
placed link. The tag never carries personal data. Part 5 describes how
Meanders reads the event.

The exact parameter names are a setting of the convention (a versioned
document in the repository), so a rename is a versioned change.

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
* **Rollout.** Phase 2, behind a flag, tested on the test forum before the live
  forum.

## Open questions

Open questions: none. Resolved by ADR-0029. The accepted recommendations are in
the design: the signing algorithm is Ed25519 (Signing and replay protection),
the reject reason list starts as stated and grows by a versioned change (ACP
list), and the poll interval is a setting (Direction of calls).
