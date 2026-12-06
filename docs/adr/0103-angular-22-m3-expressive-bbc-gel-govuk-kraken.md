# ADR-0103: Angular 22.3.2 with Material 3 Expressive, BBC GEL, GOV.UK, and Kraken palette

Status: Accepted
Date: 2026-12-06
Decided by: Owner (thulaen), who approved on 2026-12-06 replacing React 19 and
Vite with Angular `22.3.2` and Angular Material `22.3.2` (Material Design 3
Expressive) blended with BBC GEL, GOV.UK, and the Kraken.com color palette.
Drafted by an agent.
Amends: [ADR-0012](0012-source-sans-3-font.md),
[ADR-0021](0021-library-licences-and-versions.md),
[ADR-0024](0024-ideas-from-the-retired-design-pack.md),
[ADR-0025](0025-enterprise-spring-apache-and-java-additions.md),
[ADR-0081](0081-owner-approval-of-parts-27-to-33-and-stack-versions.md),
[ADR-0088](0088-modular-monolith-topology-outbox-and-repo-layout.md),
[ADR-0095](0095-maintainability-core-review-and-multi-language-mutation-gates.md),
[ADR-0098](0098-ninety-percent-mutation-bar-hundred-percent-all-other-gates.md)

## Context

Earlier specification drafts (`Part 1`, `Part 12`, `Part 15`, `Part 25`,
`Part 29`, `Part 33`, and `B4-11`..`B4-21`) specified React 19 with Vite,
TanStack Router/Query, Zustand, React Hook Form, React Aria, Style Dictionary,
and CSS Modules for the `frontend/` dashboard, while `Part 22` explicitly listed
Angular as left out.

Before Stage `B4` frontend implementation begins, the owner decided to standardize
the dashboard on **Angular `22.3.2`** and **`@angular/material@22.3.2`** with
Material Design 3 (M3) Expressive pure-CSS tokens (`--mat-sys-*`), combining
Material 3 Expressive components with BBC GEL layout/typography, GOV.UK
plain-English accessibility and Error Summary patterns, and the Kraken.com
color palette. Updating the architecture and specification before `frontend/`
code exists honors `AGENTS.md` Rule 1 (`ADR-0031`).

## Decision

Meanders replaces React 19 + Vite with **Angular `22.3.2`** across `frontend/`,
the specification, and Stage `B4` build tasks:

1. **Core framework and tooling (`frontend/`):**
   * **Framework:** **Angular `22.3.2`** (`@angular/core@22.3.2`), strictly
     using standalone components, Angular Signals, zoneless change detection,
     and strict **TypeScript 6.0.x** (`>=6.0 <6.1`, required peer of
     `@angular/compiler-cli@22.3.2` and `@angular/build@^22.3.0`; `strict:
     true`, no `any`). `pipeline/` retains TypeScript 5.x as locked in
     `pipeline/package.json`.
   * **Routing, forms, and HTTP/SSE:** `@angular/router@22.3.2` (lazy standalone
     routes and functional guards), `@angular/forms@22.3.2` typed reactive
     forms (`ReactiveFormsModule`), `@angular/common/http` (`HttpClient`) paired
     with OpenAPI-generated TypeScript clients (`ng-openapi-gen`, or
     `openapi-typescript` DTOs wrapped by typed `HttpClient` services) from
     `contracts/api/openapi.yaml`, and a typed `EventSource` + Signal client for
     `/api/v1/events` (`Last-Event-ID`).
   * **Build and bundling:** Angular CLI with the esbuild-based
     `@angular/build` application builder (`pnpm 10.x`, Node 24 LTS), emitting
     static assets served by Spring Boot `web` (zero runtime Node server, zero
     SSR).
   * **Localization, charts, and boundaries:** Angular `@angular/localize` (US
     English source locale `en-US`, translation-ready), `echarts` (Apache
     ECharts) and `sigma` (Sigma.js) paired with synchronized keyboard-sortable
     HTML/CDK tables, OpenTelemetry Web SDK, and `dependency-cruiser` + ESLint
     (`@angular-eslint`) enforcing feature-module boundaries.

2. **Component and motion system:**
   * **`@angular/material@22.3.2`** and **`@angular/cdk@22.3.2`** styled with
     **Material Design 3 (M3) Expressive** pure-CSS M3 system tokens
     (`--mat-sys-*`): stateful shape morphing, rounded/pill split-action
     controls, tonal surface hierarchy, and spring easing that collapses
     automatically under `prefers-reduced-motion: reduce` (and the in-app
     reduced-motion preference).
   * Zero commercial or non-MIT animation plugins.

3. **Explicit four-layer design system blend (zero conflicts):**
   1. **Layer 1: Angular 22 + M3 Expressive:** Interactive Material 3
      components, stateful shape transitions, elevation and tonal surface
      tokens, and responsive density (`compact`/`comfortable` obeying user
      preference without ever violating WCAG `44x44 px` / `24x24 px` target-size
      floors).
   2. **Layer 2: BBC GEL:** 12-column responsive layout grid (8 px base rhythm
      and mobile/tablet/desktop breakpoints), canonical scannable typography
      scale and rhythm (`Canon` through `Brevier` tokens mapped cleanly to
      `--mat-sys-typescale-*` on `Source Sans 3` per `ADR-0012`), readable
      `60ch`–`75ch` prose measure, and zero visual clutter.
   3. **Layer 3: GOV.UK Design System:** Plain-English task-focused copy
      (`AGENTS.md` Rule 13), single primary CTA per step, GOV.UK-pattern **Error
      Summary banner** rendered above invalidated forms linking directly to
      invalid field IDs alongside inline error messages, unmistakable
      high-contrast thick focus rings (`>= 3px` solid focus border, never
      clipped), native semantic landmarks and keyboard navigation, **WCAG 2.2
      AA**, **200%–400% browser zoom** with zero horizontal page scroll, and
      **0 `axe-core` violations**.
   4. **Layer 4: Kraken.com Color Palette:** Mapped cleanly into Material 3
      semantic color roles (`primary` deep Kraken purple `#5741D9`, electric
      violet accent `#7132F5`, dark slate/obsidian backgrounds
      `#0E0F19`/`#161829`, crisp light surfaces `#F7F7FC`/`#FFFFFF`, and
      semantic teal/amber/crimson status tokens paired with distinct status
      icons and text labels). Light surfaces are the Release 1 default with full
      M3 Expressive dark-surface token support (`#0E0F19`/`#161829`), where
      `#5741D9` and `#7132F5` serve as light-mode primary and dark-mode
      container tones (`onPrimaryContainer: #FFFFFF`) while dark-mode foreground
      text, borders, and focus rings use lighter M3 tonal tints; every
      foreground/background and UI border/focus pair is verified at build time
      and in Tier 4 for `>= 4.5:1` normal text contrast and `>= 3:1` large text
      and UI component/focus-ring contrast. Names, logos, crowns, and
      proprietary typefaces of GOV.UK, BBC, and Kraken are never used.

4. **Quality and CI parity (`ADR-0032`, `ADR-0095`, `ADR-0098`):**
   * **100% unit/component test coverage:** `Vitest` (`^4.0.8`, required peer of
     `@angular/build@^22.3.0`, distinct from `pipeline/`'s `vitest@3.2.4`) +
     Angular zoneless `TestBed` + `@angular/cdk/testing` harnesses + `MSW` +
     `axe-core` (100 percent line and branch coverage).
   * **Property-based, E2E, zoom, and accessibility:** `fast-check` property
     tests plus `Playwright` + `@axe-core/playwright` verifying 200%–400% zoom
     reflow, keyboard focus order, and Lighthouse CI / bundle budgets at 100
     percent pass.
   * **Mutation testing:** `StrykerJS` (`@stryker-mutator/core` with Vitest
     runner) enforcing `>= gates.mutation.min_score` (default 90 percent per
     `ADR-0098`) across `frontend/` and `pipeline/`.

5. **Review skill alignment (`Owner-Approval: ADR-0103`):**
   * Grants explicit owner approval (`Owner-Approval: ADR-0103`) under `ADR-0031`
     to update `.claude/skills/frontend-state-review/SKILL.md` and
     `.claude/skills/accessibility-i18n-review/SKILL.md` from React/Vite/React
     Aria/FormatJS to Angular `22.3.2`, Angular Signals,
     `@angular/material`/`@angular/cdk`, and `@angular/localize` (plus adding
     `*.scss` to Tier 1 `check-staged.sh` / `common.sh` line-limit and R8 checks
     if needed) in an immediate follow-up commit once `ADR-0103` lands on
     `main`, before Stage `B4-11` begins.

## Alternatives considered

* **Keep React 19 + Vite + React Aria + Style Dictionary:** Rejected by the
  owner; Angular 22.3.2 with `@angular/material@22.3.2` unifies routing, DI,
  reactive forms, localization, accessibility primitives (`@angular/cdk/a11y`),
  and M3 Expressive CSS tokens in one cohesive, MIT-licensed framework with no
  extra third-party state/form/CSS-in-JS churn.
* **Tailwind CSS or shadcn/ui:** Rejected; utility-class bloat and React-only
  component primitives conflict with M3 Expressive `--mat-sys-*` token
  architecture and Angular Material's built-in CDK accessibility harnesses.
* **Commercial UI or animation libraries:** Rejected (`ADR-0021`); GPL-3.0-or-later
  compatibility requires MIT/Apache-2.0 open-source packages only.

## Consequences

* **Easier:** One coherent TypeScript 6.0.x + Angular 22.3.2 + Angular Material
  22.3.2 stack removes half a dozen separate React ecosystem dependencies
  (TanStack Router/Query/Table, Zustand, React Hook Form, React Aria, FormatJS,
  Style Dictionary) and embeds accessibility harnesses directly via
  `@angular/cdk`.
* **Harder:** All active specifications (`Part 1`, `Part 3`, `Part 12`,
  `Part 15`, `Part 22`, `Part 25`, `Part 29`, `Part 33`), `docs/traceability/12`,
  and Stage `B4` build tasks (`B4-11`..`B4-21`) must stay strictly aligned on
  Angular 22.3.2 with zero leftover React/Vite references, and an immediate
  `Owner-Approval: ADR-0103` follow-up commit must update
  `.claude/skills/frontend-state-review/SKILL.md` and
  `.claude/skills/accessibility-i18n-review/SKILL.md` before `B4-11` starts.
* **To revisit:** Verify exact compatible `echarts`, `sigma`, and `openapi`
  generator package pins in `frontend/package.json` at Stage `B4-11` lockfile
  review (`ADR-0021`, `ADR-0069`).
