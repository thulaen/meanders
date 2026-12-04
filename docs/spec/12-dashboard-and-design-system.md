# Dashboard and design system

Status: Approved by the owner on 2026-12-03 (ADR-0012, ADR-0093, ADR-0094, ADR-0096)
Part: 12 of the Meanders specification
Related: [part 3](03-architecture.md), [part 8](08-ranking-learning-evaluation.md),
[part 11](11-mcp-toolkit-and-policy.md),
[part 14](14-reliability-and-operations.md),
[part 16](16-release.md),
[part 22](22-operations-and-reliability.md),
[ADR-0012](../adr/0012-source-sans-3-font.md),
[ADR-0020](../adr/0020-search-model-decisions.md),
[handoff brief](../handoff-brief.md)

## Context

The dashboard is a single-page app served by Spring Boot. A beginner must be
able to run Meanders by pointing and clicking, and every setting is also
available to agents. The brief fixes the frontend stack and the design
direction. This part specifies the architecture, tokens, accessibility, pages
and states. It covers gaps 43 to 49, 59, 93, 94 and 95.

## Goals and non-goals

### Goals

1. A calm, clear light interface that meets WCAG 2.2 AA.
2. Every setting with a tooltip generated from the settings source.
3. Honest state: loading, empty, partial, failed, offline and unsaved states are
   all designed, and a missing number is never shown as zero.
4. Every operation shows progress, an estimate and a cancel behavior.
5. A first-run wizard that connects Google, the forum, models and storage.

### Non-goals

* Server-side rendering. A Node server would cost scarce RAM, and the dashboard
  sits behind Spring Security on the home network.
* A dark theme in release 1. The brief fixes a light theme.
* Using the name, logo, crown or typeface of GOV.UK, the BBC or Kraken.

## Design

### Stack

| Concern | Choice |
|---|---|
| Language | TypeScript with the strictest settings |
| Framework | React with the React Compiler |
| Build | Vite, static output served by Spring Boot |
| Packages | pnpm, with the store on the second SSD |
| API client | Typed client generated from the OpenAPI contract (openapi-typescript or Orval) |
| Routing | TanStack Router |
| Server data | TanStack Query |
| Local state | Zustand |
| Forms | React Hook Form with Zod |
| Components | React Aria |
| Styling | CSS Modules with tokens built by Style Dictionary |
| Tables | TanStack Table with TanStack Virtual |
| Charts | Apache ECharts |
| Link graph | Sigma.js |
| Live data | Server-Sent Events |
| Telemetry | OpenTelemetry web SDK |
| Text | FormatJS, US English, ready for other locales |

The code is organized by feature, mirroring the backend modules, with
boundaries enforced by dependency-cruiser. Versions are chosen at build time
under ADR-0021.

### Design direction

The direction is a light interface that takes its principles from three public
design systems: the GOV.UK Design System, BBC GEL and Kraken. Only the ideas are
used, and the dashboard has no dark theme in release 1. The principles borrowed
are:

* **From GOV.UK:** error summaries, step-by-step flows, plain-language
  guidance, form patterns and the accessibility standard.
* **From BBC GEL:** a typographic scale, cards and a responsive grid.
* **From Kraken:** the feel of the light palette.

The owner approves the palette once the first tokens exist, through a preview
page in the dashboard that shows every token pair with its contrast ratio.

Names, logos and typefaces of those systems are never used.

### Tokens

Tokens are defined in JSON and built by Style Dictionary into CSS custom
properties, for color, spacing, type, radius, elevation, motion and focus.

* **Font:** Source Sans 3 (ADR-0012), served locally as a subset, with a system
  fallback and `font-display: swap`. The font files are in the bundle so the
  dashboard never calls a font service.
* **Type scale:** a modular scale based on 16 px, with line heights of 1.5 for
  body text. Text can grow to 200 percent with no loss.
* **Color:** a light palette. Text and interactive element pairs have
  contrast of at least 4.5 to 1 for text and 3 to 1 for large text and for
  interface components, and a build check computes every pair. The check runs in Tier 2 as part of the
  token build, and the Tier 4 audit repeats it. Color is never
  the only carrier of meaning: status uses an icon and a label as well.
* **Spacing and grid:** an 8 px base, a 12-column responsive grid, and
  breakpoints at mobile, tablet and desktop widths.
* **Focus:** a visible, high-contrast focus ring of at least 3 px, never
  hidden by a component.
* **Motion:** short and plain, and off when the reduced-motion setting is on or
  the operating system asks for it (gap 49).

### Accessibility (WCAG 2.2 AA, gaps 94 and 95)

* All components come from React Aria or follow its patterns, so keyboard,
  focus and ARIA behavior are tested at the source.
* **Synchronized data tables & non-color indicators (Gaps 197, 206 / #101, #110):**
  Every `<canvas>` (Apache ECharts) chart and WebGL (Sigma.js) link-graph view
  pairs with a synchronized, keyboard-sortable HTML data table exposing the
  identical dataset to keyboard and screen-reader users. Every green/amber/red
  status badge carries a distinct icon shape (`✓` circle, `!` triangle, `✕`
  octagon) and explicit text label, and multi-line charts use distinct
  dashed/solid stroke patterns (WCAG 1.4.1).
* **Reflow at 200%–400% zoom & mobile viewports (Gap 213 / #117):** Playwright
  asserts zero horizontal overflow and zero clipped action buttons across 200%
  and 400% browser zoom and narrow viewports (WCAG 1.4.10).
* Pages are navigable by keyboard in a logical focus order. Target sizes meet
  the 2.2 minimum. Dragging has an alternative.
* Forms follow the GOV.UK pattern: labels above fields, hints, an error summary
  at the top with links to each field, and messages that say what to do.
* Storybook stories with the accessibility add-on and axe-core checks run in
  component tests (Tier 2). Lighthouse CI and end-to-end axe runs happen in
  Tier 4. The automated audit before each release is that Tier 4 run on the
  release candidate commit: Lighthouse CI, axe end to end, keyboard and
  focus-order tests and a contrast check. The accessibility statement that the
  dashboard publishes is generated from its results.
  Screen-reader testing is an optional owner check outside the gates.
* The GOV.UK Service Standard is used as a product checklist: understand the
  user, make it simple, make it accessible, and measure success. A short
  checklist file records the answers for each release.

### Tooltips (gap 44)

Each setting has a tooltip generated from its declaration (part 3): what it
does, pros and cons, and the recommended value. The tooltip is a button that
opens a popover that can be dismissed with Escape, and it is available to
screen readers. A build check fails if a setting has no tooltip text.

### Pages

| Page | Purpose |
|---|---|
| Overview | **"Since your last visit"** plain-English summary card (Gap 202 / #106), one-click **Vacation / Pause Mode** toggle (Gap 195 / #99), health, key measures with lineage, pending decisions, recent changes |
| Pages | All forum pages with filters, state, signals, and read-only **Pre-Publish Draft Check** paste box scoring `C1`–`C20`, `C6` cannibalization, and candidate links before manual forum paste (Gap 205 / #109) |
| Topic groups | Groups, their health and rotation |
| Opportunities | Candidates, plans from the ledger, and one-click **Copy Writer Brief** Markdown export for manual Claude writing (Gap 204 / #108) |
| Link graph | A bounded WebGL view of the link graph and clusters paired with a synchronized keyboard-accessible table (Gap 197 / #101) |
| Link suggestions | Suggestions, acceptance rates, rejection reasons, admin deep-link target (`/suggestions/<uuid>`, Gap 200 / #104), 30-day "Why Wasn't Page X Suggested?" veto lookup (Gap 227 / #131), and anonymized **Minimal Repro Bundle** export (Gap 231 / #135) |
| Tuning and experiments | Tuned versions, experiments, plain-English Z3/stats explanations (Gap 198 / #102), "why this changed", rollback with mandatory pre-rollback **Impact Preview** modal showing overwritten agent tweaks, re-embedding triggers, or bound changes (Gap 257 / ADR-0097) |
| Search model | Signal weights, forecasts and update windows (part 21) |
| Model hub | Browse, download, swap and delete models (with pre-rollback Impact Preview) |
| Runs and logs | Jobs, workflows, progress, and live Loki/Tempo links (ADR-0093) |
| Health | All 16 services, resources, per-directory SSD growth forecaster ("months until 80%", Gap 226 / #130), incidents, and the XenForo panel |
| Settings | All settings by module and collapsible family groups (generated from `contracts/methods/settings.yaml`, Gap 245), versions, profiles, interactive visual **What-If Preview** diff table before saving (Gap 203 / #107), and pre-rollback **Impact Preview** modal (Gap 257) |
| Error center | Errors with "copy diagnostics" and plain-English Z3/error summaries |
| Approvals | Durable **Async Approval Inbox** (`mcp.approval.inbox_expiry_hours`, part 11, ADR-0094, Gap 196 / #100) for `data.purge`, destructive `restore.start`, security/key writes, and tainted-session confirmation tokens, with `aria-live="polite"` announcements and deterministic next-row focus restoration on item removal (Gap 257) |

### Live progress and states (part 22 item 7)

* **Updates** use Server-Sent Events from `SseEmitter`. Each event has a
  monotonic id, the server sends heartbeats and keeps a bounded replay buffer,
  and it honors `Last-Event-ID`. If the buffer expired, the client fetches a
  fresh snapshot. A lost connection is shown as lost, never as success.
* **States.** Unknown, pending, partial, failed and healthy are distinct. A
  missing sample shows as unknown, not zero. Every statistic names its unit,
  denominator, range and freshness.
* **Progress.** Every long operation shows a bar, a percentage where it can be
  computed, and an estimate that follows part 22 item 8: when arrivals reach
  or pass capacity, it says "No finite drain estimate at current capacity" and
  names the limiting resource.
* **Cancel.** Each operation says whether cancel is immediate, at the next
  checkpoint or not available, and what is kept.
* **Multi-tab & live-agent concurrency (Gap 257 / ADR-0097).** Editable forms,
  Settings, Model Hub, and Approval Inbox mutations send `If-Match` / `ETag`
  version headers and synchronize open browser tabs via `BroadcastChannel` +
  SSE invalidation; when an autonomous agent or second tab mutates state first,
  the UI surfaces a structured conflict-diff modal instead of silently
  overwriting changes. Virtualized batch queues announce row removal via
  `aria-live="polite"` and restore keyboard focus to the next remaining row.
* **Unsaved changes.** A form with edits warns before leaving, and keeps the
  draft in memory only, never in browser storage that outlives the session
  without consent.
* **Offline.** If the dashboard loses the server, it shows the offline state,
  keeps read-only data already loaded and retries with back-off.

### Error center and diagnostics (gap 48, part 22 item 6)

The error center lists incidents with stable grouping. "Copy diagnostics"
builds a text and JSON bundle: error code, environment versions, reproducible
steps, related trace ids and settings digests. A `Redactor` works on an
allowlist of safe fields. The owner sees a preview before copying. It never
includes tokens, private forum content or signed payloads.

Repairs are typed operations with permission, preconditions, an idempotency
key, progress, postconditions and an audit entry. There is no shell, SQL or
script box. A repair keeps running if the browser disconnects.

### Notifications (gap 46)

Finished runs, incidents, approvals needed and large-change notices appear in a
notification list. Browser notifications are optional and need the owner's
permission. Email is optional, off by default, and uses a mail server that the owner
configures as a setting. Notices never contain private data.

### First-run wizard & first-boot enrollment (gap 47, Gap 201 / #105)

First-boot owner password and TOTP enrollment require a one-time enrollment
token printed solely to the local Dell console log and complete only after one
verified 6-digit TOTP code plus recovery-code download confirmation (part 13;
optional WebAuthn Passkey enrollment offered alongside TOTP, Gap 190 / #94).
Wizard steps: set the site name and addresses (stored only in encrypted settings),
choose the data drive and check free space, connect Google with the loopback
steps of part 5, create a forum API key, pick and download models, set the
backup target and test it, confirm the `balanced` profile (ADR-0076) and review limits. Each step checks
its result, can be skipped to finish later, and shows what remains. This order is the wizard order.

### Data lineage (gap 59)

Every number on the dashboard has a "Where does this come from?" control. It
shows the source, the query, the date range, the data freshness, whether the
value is provisional, the model and settings version and the code version. The
control is built into the number component, so a number without lineage fails a
test. The values come from fixed sources: the settings version from the
versioned settings history (part 11), the model version from the model registry
(part 8) and vector versioning (part 4), and the code version from the build information
that the release record of part 16 stores (version and commit).

### Maintenance page and banners

A maintenance calendar page shows each cadence of part 23 with its last result,
next run, overdue items and waivers near expiry. A banner on the health page
shows open P0 and P1 issues from Aegis. Both read from the Aegis API and show
"unknown" when it is unreachable.

### Model hub page

It works like a model manager. It shows size, memory fit (and GPU memory fit for
a future worker), licence and role. Downloads are resumable and checksummed.
Swapping the active model for a role is an autonomous `Tune`-tier action under
ADR-0094 (`REQ-11-066`) bounded by OPA, Z3 SMT, and `M1` guardrails (it emits
an immediate warning, keeps the prior model pinned for instant rollback, and
starts the pausable re-embedding job with vector versioning of part 4 if it
changes the embedding space; only a session tainted by `untrusted_text_read`
must route through the Async Approval Inbox).

### Performance budgets (gap 93)

Core Web Vitals targets (largest contentful paint, interaction to next paint,
cumulative layout shift) and a bundle size limit are set in size-limit and
Lighthouse CI configuration, and fail Tier 4 if exceeded. Large tables are
virtualized. Charts load on demand.

### Security of the front end

A strict Content Security Policy, no inline scripts, no third-party scripts,
same-site cookies, CSRF protection for state-changing requests, and no secrets
in the bundle (a check scans the build output).

## Alternatives considered

* **Next.js.** Rejected: server cost.
* **A component library with its own look.** Rejected: it would fight the
  design direction and add weight. React Aria is behavior without styling.
* **Dark theme now.** Deferred.

## Cross-cutting concerns

* **Security.** See above and part 13.
* **Privacy.** The web telemetry carries no page text or personal data.
* **Testing.** Component tests with Vitest and React Testing Library, MSW for
  the API, Playwright for journeys, visual tests, axe, Lighthouse, and mutation
  tests with Stryker.
* **Observability.** The web SDK sends traces to the local collector, with the
  same trace ids as the server.
* **Rollout.** Release 1 ships all 14 dashboard pages as their backing modules
  complete across `B1`–`B4` (ADR-0089, ADR-0091), starting with the shell,
  settings, health, runs, and the wizard.

## Open questions

Open questions: none. Resolved by ADR-0029.
