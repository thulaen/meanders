# Dashboard and design system

Status: Approved by the owner on 2026-12-06 (ADR-0012, ADR-0093, ADR-0094, ADR-0096, ADR-0103)
Part: 12 of the Meanders specification
Related: [part 3](03-architecture.md), [part 8](08-ranking-learning-evaluation.md),
[part 11](11-mcp-toolkit-and-policy.md),
[part 14](14-reliability-and-operations.md),
[part 16](16-release.md),
[part 22](22-operations-and-reliability.md),
[ADR-0012](../adr/0012-source-sans-3-font.md),
[ADR-0020](../adr/0020-search-model-decisions.md),
[ADR-0103](../adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md),
[handoff brief](../handoff-brief.md)

## Context

The dashboard is a single-page app served by Spring Boot. A beginner must be
able to run Meanders by pointing and clicking, and every setting is also
available to agents. [ADR-0103](../adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md)
establishes Angular `22.3.2` and `@angular/material@22.3.2` (Material Design 3
Expressive) blended with BBC GEL layout and typography, GOV.UK plain-English
accessibility and error patterns, and the Kraken.com color palette. This part
specifies the architecture, tokens, accessibility, pages and states. It covers
gaps 43 to 49, 59, 93, 94 and 95.

## Goals and non-goals

### Goals

1. A calm, clear interface using Kraken.com colors (crisp light surfaces as
   Release 1 default alongside Material 3 Expressive dark-surface tokens) that
   meets WCAG 2.2 AA with zero `axe-core` violations.
2. Every setting with a tooltip generated from the settings source.
3. Honest state: loading, empty, partial, failed, offline and unsaved states are
   all designed, and a missing number is never shown as zero.
4. Every operation shows progress, an estimate and a cancel behavior.
5. A first-run wizard that connects Google, the forum, models and storage.

### Non-goals

* Server-side rendering (`@angular/ssr`). A Node server would cost scarce RAM,
  and the dashboard sits behind Spring Security on the home network.
* Commercial or non-MIT UI or animation plug-ins (`ADR-0021`, `ADR-0103`).
* Using the name, logo, crown or typeface of GOV.UK, the BBC or Kraken.

## Design

### Stack

| Concern | Choice |
|---|---|
| Language | TypeScript `6.0.x` (`>=6.0 <6.1`, peer of `@angular/compiler-cli@22.3.2`) with the strictest settings (`strict`, `strictTemplates`, no `any`) |
| Framework | Angular `22.3.2` (`@angular/core@22.3.2`, standalone components, Angular Signals, zoneless change detection) |
| Build | Angular CLI with the esbuild-based `@angular/build` application builder; static output served by Spring Boot `web` |
| Packages | `pnpm 10.x` on Node 24 LTS, with the store on the second SSD |
| API client | Typed Angular `HttpClient` services and DTOs generated from `contracts/api/openapi.yaml` (`ng-openapi-gen`, or `openapi-typescript` DTOs wrapped by typed `HttpClient` services) |
| Routing | `@angular/router@22.3.2` (lazy standalone routes and functional guards) |
| Server data and state | Angular Signals (`signal`, `computed`, `effect`, `resource`) with `@angular/common/http` (`HttpClient` interceptors) |
| Forms | `@angular/forms@22.3.2` typed reactive forms (`ReactiveFormsModule`) with GOV.UK Error Summary validation |
| Components and motion | `@angular/material@22.3.2` and `@angular/cdk@22.3.2` styled with Material Design 3 (M3) Expressive pure-CSS `--mat-sys-*` tokens |
| Styling | SCSS and CSS design-token layer (`@use '@angular/material' as mat;`) mapping tokens to `--mat-sys-*` custom properties |
| Tables | `@angular/material/table` and `@angular/cdk/table` with `@angular/cdk/scrolling` virtual scroll |
| Charts | Apache ECharts (`echarts`) paired with synchronized keyboard-sortable HTML tables |
| Link graph | Sigma.js (`sigma`) paired with synchronized keyboard-sortable HTML tables |
| Live data | Server-Sent Events (`EventSource` + Signal store honoring `Last-Event-ID`) |
| Telemetry | OpenTelemetry web SDK |
| Text | `@angular/localize`, US English (`en-US`), ready for other locales |

The code is organized by feature, mirroring the backend modules, with
boundaries enforced by `dependency-cruiser` and `@angular-eslint`. Versions are
locked in `frontend/package.json` under `ADR-0021`, `ADR-0069`, and
`ADR-0103`.

### Design direction (four-layer blend, ADR-0103)

The design system blends four complementary layers with zero conflicts:

1. **Angular 22 + Material Design 3 (M3) Expressive:** Interactive
   `@angular/material@22.3.2` components, stateful shape morphing, rounded and
   pill split-action controls, tonal surface hierarchy, spring easing via pure
   CSS `--mat-sys-*` tokens, and responsive density (`compact` and
   `comfortable` obeying user preference without violating WCAG `44x44` px or
   `24x24` px target floors).
2. **BBC GEL:** 12-column responsive layout grid, canonical scannable
   typography scale and rhythm (`Canon` through `Brevier` tokens mapped to
   `--mat-sys-typescale-*`), readable `60ch`–`75ch` prose measure, and zero
   visual clutter.
3. **GOV.UK Design System:** Plain-English task-focused copy (rule 13), single
   primary call to action per step, GOV.UK-pattern **Error Summary banner**
   above invalidated forms linking directly to invalid field IDs alongside
   inline error messages, unmistakable high-contrast thick focus rings
   (`>= 3px` solid border), native semantic landmarks, and keyboard navigation
   at **WCAG 2.2 AA** across **200%–400% zoom** with zero horizontal page
   scroll and **0 `axe-core` violations**.
4. **Kraken.com color palette:** Mapped cleanly into Material 3 semantic color
   roles (`primary` deep Kraken purple `#5741D9`, electric violet accent
   `#7132F5`, dark slate/obsidian backgrounds `#0E0F19` and `#161829`, crisp
   light surfaces `#F7F7FC` and `#FFFFFF`, and semantic teal, amber, and
   crimson status tokens). Crisp light surfaces render on initial boot by
   default when no user preference is saved, alongside an in-app appearance
   selector supporting dark obsidian surfaces (`#0E0F19` and `#161829`) and
   optional `prefers-color-scheme` sync; `#5741D9`
   and `#7132F5` serve as light-mode primary and dark-mode container tones
   (`onPrimaryContainer: #FFFFFF`), while dark-mode foreground text, borders,
   and focus rings use lighter M3 tonal tints meeting `>= 4.5:1` / `>= 3:1`.

The owner approves the palette once the first tokens exist, through a preview
page in the dashboard that shows every light and dark token pair with its
contrast ratio.

Names, logos, crowns and typefaces of GOV.UK, the BBC and Kraken are never
used.

### Tokens

Design tokens live in SCSS/CSS (`--mat-sys-*` M3 Expressive system tokens plus
BBC GEL and GOV.UK layout/focus tokens) covering color, spacing, typography,
radius/shape, elevation, motion and focus.

* **Font:** Source Sans 3 (`ADR-0012`), served locally as a subset, with a
  system fallback and `font-display: swap`. The font files are in the bundle so
  the dashboard never calls a font service.
* **Type scale:** BBC GEL `Canon` through `Brevier` modular scale mapped to
  `--mat-sys-typescale-*` on a 16 px body base with line height `1.5` and
  `60ch`–`75ch` prose measure. Text scales to 200%–400% with no loss.
* **Color:** Kraken.com palette mapped to `--mat-sys-*` semantic roles (light
  surfaces `#F7F7FC` and `#FFFFFF` by default, dark obsidian/slate surfaces
  `#0E0F19`/`#161829`, primary `#5741D9`, accent `#7132F5`, semantic
  teal/amber/crimson). Every text and interactive element pair has contrast of
  at least `4.5:1` for normal text and `3:1` for large text, UI borders and
  focus rings; a build check computes every pair in Tier 2 as part of the token
  build, and Tier 4 repeats it. Color is never the only carrier of meaning:
  status uses an icon and a label as well.
* **Spacing and grid:** an 8 px base rhythm, a BBC GEL 12-column responsive
  grid, and breakpoints at mobile, tablet and desktop widths.
* **Focus:** a visible, high-contrast solid focus ring of at least `3px`, never
  hidden or clipped by `overflow: hidden`.
* **Motion:** M3 Expressive pure-CSS spring easing and stateful shape morphing
  (`--mat-sys-motion-*`), collapsing automatically to zero duration when
  `prefers-reduced-motion: reduce` or the in-app reduced-motion setting is on
  (gap 49; zero commercial or non-MIT animation plug-ins).

### Accessibility (WCAG 2.2 AA, gaps 94 and 95)

* All interactive components come from `@angular/material@22.3.2` and
  `@angular/cdk@22.3.2` (`@angular/cdk/a11y` `FocusTrap`, `LiveAnnouncer`,
  `FocusKeyManager`) or documented CDK-backed patterns, so keyboard, focus and
  ARIA behavior are tested at the source via `@angular/cdk/testing` harnesses.
* **Synchronized data tables and non-color indicators (Gaps 197, 206 / #101, #110):**
  Every `<canvas>` (Apache ECharts) chart and WebGL (Sigma.js) link-graph view
  pairs with a synchronized, keyboard-sortable HTML/CDK data table exposing the
  identical dataset to keyboard and screen-reader users. Every green/amber/red
  status badge carries a distinct icon shape (`✓` circle, `!` triangle, `✕`
  octagon) and explicit text label, and multi-line charts use distinct
  dashed/solid stroke patterns (WCAG 1.4.1).
* **Reflow at 200%–400% zoom and mobile viewports (Gap 213 / #117):**
  Playwright asserts zero horizontal page overflow and zero clipped action
  buttons across 200% and 400% browser zoom and narrow viewports (WCAG 1.4.10).
* Pages are navigable by keyboard in logical DOM focus order with semantic
  landmarks (`header`, `nav`, `main`, `footer`). Touch and pointer target sizes
  preserve `44x44` px / `24x24` px WCAG 2.2 minimums even in `compact` density.
  Dragging has a keyboard alternative.
* Forms follow the GOV.UK pattern: labels above fields, hints, an Error
  Summary banner at the top linking directly to invalid field IDs, and
  plain-English inline messages that say what to do.
* `Vitest` component tests using `@angular/cdk/testing` harnesses and
  `axe-core` run in Tier 2. Lighthouse CI and Playwright `@axe-core/playwright`
  end-to-end runs happen in Tier 4 (0 violations required). The automated audit
  before each release is that Tier 4 run on the release candidate commit:
  Lighthouse CI, axe end to end, keyboard and focus-order tests and a contrast
  check. The accessibility statement that the dashboard publishes is generated
  from its results. Screen-reader testing is an optional owner check outside
  the gates.
* The GOV.UK Service Standard is used as a product checklist: understand the
  user, make it simple, make it accessible, and measure success. A short
  checklist file records the answers for each release.

### Tooltips (gap 44)

Each setting has a tooltip generated from its declaration (part 3): what it
does, pros and cons, and the recommended value. The tooltip is a button that
opens an accessible Material/CDK popover that can be dismissed with Escape,
returns focus to the trigger button, and is available to screen readers. A
build check fails if a setting has no tooltip text.

### Pages

| Page | Purpose |
|---|---|
| Overview | **"Since your last visit"** plain-English summary card (Gap 202 / #106), one-click **Vacation / Pause Mode** toggle (Gap 195 / #99), health, key measures with lineage, pending decisions, recent changes |
| Pages | All forum pages with filters, state, signals, and read-only **Pre-Publish Draft Check** paste box scoring `C1`–`C20`, `C6` cannibalization, and candidate links before manual forum paste (Gap 205 / #109) |
| Topic groups | Groups, their health and rotation |
| Opportunities | Candidates, plans from the ledger, and one-click **Copy Writer Brief** Markdown export for manual Claude writing (Gap 204 / #108) |
| Link graph | A bounded WebGL view of the link graph and clusters paired with a synchronized keyboard-accessible table (Gap 197 / #101) |
| Link suggestions | Suggestions, acceptance rates, rejection reasons, admin deep-link target (`/suggestions/<uuid>`, Gap 200 / #104), 30-day "Why Wasn't Page X Suggested?" veto lookup (Gap 227 / #131), and anonymized **Minimal Repro Bundle** export (Gap 231 / #135) |
| Tuning and experiments | Tuned versions, experiments, plain-English Z3/stats explanations (Gap 198 / #102), "why this changed," rollback with mandatory pre-rollback **Impact Preview** modal showing overwritten agent tweaks, re-embedding triggers, or bound changes (Gap 257 / ADR-0097) |
| Search model | Signal weights, forecasts and update windows (part 21) |
| Model hub | Browse, download, swap and delete models (with pre-rollback Impact Preview) |
| Runs and logs | Jobs, workflows, progress, and live Loki/Tempo links (ADR-0093) |
| Health | All 16 services, resources, per-directory SSD growth forecaster ("months until 80%," Gap 226 / #130), incidents, and the XenForo panel |
| Settings | All settings by module and collapsible family groups (generated from `contracts/methods/settings.yaml`, Gap 245), versions, profiles, interactive visual **What-If Preview** diff table before saving (Gap 203 / #107), and pre-rollback **Impact Preview** modal (Gap 257) |
| Error center | Errors with "copy diagnostics" and plain-English Z3/error summaries |
| Approvals | Durable **Async Approval Inbox** (`mcp.approval.inbox_expiry_hours`, part 11, ADR-0094, Gap 196 / #100) for `data.purge`, destructive `restore.start`, security/key writes, and tainted-session confirmation tokens, with `aria-live="polite"` announcements (`LiveAnnouncer`) and deterministic next-row focus restoration on item removal (Gap 257) |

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
* **Multi-tab and live-agent concurrency (Gap 257 / ADR-0097).** Editable
  forms, Settings, Model Hub, and Approval Inbox mutations send `If-Match` /
  `ETag` version headers and synchronize open browser tabs via
  `BroadcastChannel` + SSE invalidation; when an autonomous agent or second tab
  mutates state first, the UI surfaces a structured conflict-diff modal instead
  of silently overwriting changes. Virtualized batch queues announce row removal
  via `aria-live="polite"` and restore keyboard focus to the next remaining row.
* **Unsaved changes.** A form with edits warns before leaving (via functional
  `canDeactivate` router guard), and keeps the draft in memory only, never in
  browser storage that outlives the session without consent.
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
permission. Email is optional, off by default, and uses a mail server that the
owner configures as a setting. Notices never contain private data.

### First-run wizard and first-boot enrollment (gap 47, Gap 201 / #105)

First-boot owner password and TOTP enrollment require a one-time enrollment
token printed solely to the local Dell console log and complete only after one
verified 6-digit TOTP code plus recovery-code download confirmation (part 13;
optional WebAuthn Passkey enrollment offered alongside TOTP, Gap 190 / #94).
Wizard steps: set the site name and addresses (stored only in encrypted
settings), choose the data drive and check free space, connect Google with the
loopback steps of part 5, create a forum API key, pick and download models, set
the backup target and test it, confirm the `balanced` profile (ADR-0076) and
review limits. Each step checks its result, can be skipped to finish later, and
shows what remains. This order is the wizard order.

### Data lineage (gap 59)

Every number on the dashboard has a "Where does this come from?" control. It
shows the source, the query, the date range, the data freshness, whether the
value is provisional, the model and settings version and the code version. The
control is built into the number component, so a number without lineage fails a
test. The values come from fixed sources: the settings version from the
versioned settings history (part 11), the model version from the model registry
(part 8) and vector versioning (part 4), and the code version from the build
information that the release record of part 16 stores (version and commit).

### Maintenance page and banners

A maintenance calendar page shows each cadence of part 23 with its last result,
next run, overdue items and waivers near expiry. A banner on the health page
shows open P0 and P1 issues from Aegis. Both read from the Aegis API and show
"unknown" when it is unreachable.

### Model hub page

It works like a model manager. It shows size, memory fit (and GPU memory fit
for a future worker), licence and role. Downloads are resumable and checksummed.
Swapping the active model for a role is an autonomous `Tune`-tier action under
ADR-0094 (`REQ-11-066`) bounded by OPA, Z3 SMT, and `M1` guardrails (it emits
an immediate warning, keeps the prior model pinned for instant rollback, and
starts the pausable re-embedding job with vector versioning of part 4 if it
changes the embedding space; only a session tainted by `untrusted_text_read`
must route through the Async Approval Inbox).

### Performance budgets (gap 93)

Core Web Vitals targets (largest contentful paint, interaction to next paint,
cumulative layout shift) and bundle size limits are enforced by Angular CLI
`budgets` in `angular.json`, `size-limit`, and Lighthouse CI configuration, and
fail Tier 4 if exceeded. Large tables use `@angular/cdk/scrolling`
virtualization. Charts and heavy routes load lazily on demand.

### Security of the front end

A strict Content Security Policy, no inline scripts, no third-party scripts,
same-site cookies, CSRF protection for state-changing requests, and no secrets
in the bundle (a check scans the build output).

## Alternatives considered

* **Angular SSR (`@angular/ssr`):** Rejected: extra Node runtime server cost.
* **Alternative SPA frameworks and utility-CSS toolkits:** Rejected by the
  owner (`ADR-0103`); Angular `22.3.2` with `@angular/material@22.3.2` provides
  unified signals, router, reactive forms, localization, CDK accessibility
  primitives, and M3 Expressive pure-CSS tokens with fewer dependencies.
* **Commercial or non-MIT animation plug-ins:** Rejected (`ADR-0021`,
  `ADR-0103`).

## Cross-cutting concerns

* **Security.** See above and part 13.
* **Privacy.** The web telemetry carries no page text or personal data.
* **Testing.** Unit and component tests with `Vitest`, Angular zoneless
  `TestBed`, `@angular/cdk/testing` harnesses, and `axe-core`; `MSW` for the
  API; `fast-check` for property tests; `Playwright` + `@axe-core/playwright`
  for journeys, 200%–400% zoom reflow, visual tests, and Lighthouse CI; and
  `StrykerJS` (`>= gates.mutation.min_score` per `ADR-0098`).
* **Observability.** The web SDK sends traces to the local collector, with the
  same trace ids as the server.
* **Rollout.** Release 1 ships all 14 dashboard pages as their backing modules
  complete across `B1`–`B4` (ADR-0089, ADR-0091), starting with the shell,
  settings, health, runs, and the wizard.

## Open questions

Open questions: none. Resolved by ADR-0029 and ADR-0103.
