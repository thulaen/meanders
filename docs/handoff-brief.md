# Meanders handoff brief

Status: Input for the specification. Not a specification.
Revision: 4 (tiered hard-blocking quality gates on trunk; revision 3 added trunk-based development)
Owner: thulaen
Repository: https://github.com/thulaen/meanders
Date: 2026-12-01
Audience: Build agents (Claude Code on the build accounts, Antigravity)

## Purpose of this document

This brief records every decision, constraint, and requirement agreed with the
owner before any specification or code exists. The build agents can't see the
conversations in which these decisions were made, so this document is their
only source for them.

Use this brief to write the full specification. Don't write any code until the
owner has approved the specification.

Where this brief says "decided", treat the point as fixed. Where it says
"open", the specification must propose an answer and ask the owner.

## Ground rules for the build agents

1. **Specification first.** No code, scaffolding, or build scripts before the
   owner approves the specification that covers them.
2. **Every module has a specification** before it has code. A change to
   behavior starts with a change to the specification.
3. **The 400-line file limit and the 80-character line limit apply to code
   only.** Specifications and documentation have no length limit.
4. **Nothing is hardcoded.** Every value that could change is a setting with a
   default, documented limits, and a tooltip.
5. **Mandatory reviews** (see [Mandatory review skills](#mandatory-review-skills))
   run before every commit to `main`, including documentation commits.
6. **Clean-room rule.** Methods inspired by patents or papers are written from
   the published idea only. Never copy claims, code, formulas, or wording.
   Record the source and a clean-room note for each method.
7. **Account split.** The build accounts and Antigravity build Meanders. They
   never run the SEO autopilot, connect the owner's SEO connectors, or edit
   the live ledger. Those belong to the owner's runtime Claude account.
8. **No Python and no WSL, anywhere.**
9. **Trunk-based development.** Every agent works directly on `main`. No
   branches and no pull requests. Commit small, complete, reviewed changes;
   run `git pull --rebase` before starting and before every push; never
   force-push. Unfinished features stay hidden behind feature flags.
10. **Every quality gate hard-blocks** at its tier: commit, push, the trunk
   check after every push, and release (see
   [Quality gate tiers](#quality-gate-tiers-decided)). Never bypass a hook
   (`--no-verify` is forbidden and blocked).

## Context

### The site

* The site runs XenForo 2.3.14. The forum lives under `{FORUM_ROOT}` and holds
  more than 60,000 threads and resources.
* Topics are broad: creative and technical subjects, regional culture,
  finance and business terms, entertainment, sport, and news. The real topic
  groups are settings, not repository content.
* Other hosts ({SITE_DOMAIN} outside the forum path and {OTHER_OWNED_HOSTS})
  count as existing content for duplicate checks but are never link targets.
* Search traffic comes from several audience countries. The real list is a
  setting.

### What exists today

The owner runs a Claude plugin called **seo-cluster-writer** (v0.9.0) on the
runtime account, in the Claude desktop app on Windows. Meanders must
eventually take over its data-heavy parts. The plugin has:

* **Pillar mode.** The owner gives a pillar URL. Claude plans a topical
  cluster from DataForSEO data and writes one article at a time, following
  the owner's "SEO topical cluster writer, v3" prompt (740 to 850 words,
  strict voice rules, one internal link, one research link, no em dashes or
  colons, plus a STATE footer, check block, and keyword table).
* **Autopilot.** Claude picks up to 4 articles a day from Search Console
  data, with or without DataForSEO: a four-tier ladder (support pages ranking
  8 to 30, then 31 to 50, then gap articles, then expansion articles), link
  pacing limits, support rounds, topic-group rotation, anchor rotation, and
  canonical URL rules.
* **A ledger** in a Claude Sheet ("Fallback run ledger": sheets Ledger, Pages,
  Groups), maintained automatically by Claude.
* **A clean-room information gain audit** (claim map against the "already
  seen" set: top results, People Also Ask, and the site's own pages).
* **A rule checker** that measures the v3 rules on every draft.
* **Data sources.** DataForSEO through its remote MCP server, Google Search
  Console through the Windsor.ai connector (trial: 28 days of history), and
  the Claude desktop app's built-in browser for forum search.

Copy the plugin's reference files (autopilot rules, information gain method,
natural keyword rules, ranking craft, and the rule checker) into
`reference/plugin/` so Meanders reproduces the same logic exactly.

### Why Meanders

The plugin works but is limited by chat-based tools: browser forum search, a
spreadsheet ledger, no embeddings, no knowledge graph, no learning from
outcomes, and no way to place internal links on the forum. Meanders is the
engine that removes those limits.

## Product goals

1. Find, plan, and support content opportunities from first-party data
   (Search Console, GA4, XenForo), with machine learning that improves from
   real outcomes.
2. Suggest highly relevant **internal links** across the forum, delivered to a
   XenForo add-on where the owner accepts or rejects them, with every decision
   feeding back into training.
3. Prevent duplication and cannibalization across 60,000+ threads.
4. Give Claude and other agents an MCP toolkit to inspect and tune everything
   while Meanders runs.
5. Be usable by a beginner through point-and-click, while exposing every
   setting to agents.
6. Meet enterprise standards for quality, security, reliability, and
   observability.

## Non-goals

* Meanders doesn't write articles and never calls a paid model API. Writing
  stays in Claude on the owner's subscription plans.
* Meanders isn't a public web service. It serves one owner on the home
  network, with one site for now (multi-site ready).
* Meanders doesn't run anything on the owner's Windows PC beyond a browser
  window and, optionally, a small MCP bridge.

## Hard constraints (decided)

| Area | Constraint |
|---|---|
| Name | Meanders. Repository `thulaen/meanders`. |
| Language (UI and docs) | US English. |
| Where it runs | Everything runs on the Dell (Linux). The Windows PC only shows the dashboard and runs Claude. |
| Backend | Java (current LTS at spec time) with Spring Boot (current stable at spec time) and Spring Modulith: a strict modular monolith. |
| Frontend | React with TypeScript, a single-page app served by Spring Boot. |
| XenForo add-on | PHP, the only non-Java, non-TypeScript component. |
| Forbidden | Python, WSL, Docker Desktop, and build caches on any OS drive. |
| Compute | CPU only for now. Every heavy job sits behind a compute-backend interface so a GPU worker can be plugged in later. |
| RAM | Dell: 12 GB maximum for everything Meanders runs, enforced as a hard cap. Windows PC: negligible. |
| Scale-out | Designed so more PCs can join as workers. |
| Design | BBC GEL × GOV.UK Design System × Kraken (light palette). Light theme only. No cyberpunk styling. |
| Accessibility | WCAG 2.2 AA. |
| Hardcoding | None. Every value is configurable. |
| Code style | Adapted NASA coding rules, files of 400 lines maximum, lines of 80 characters maximum (code only). |
| Embeddings | 1024 dimensions, never truncated. 8k-token chunks for long posts. |
| Methods | 200 content methods and 200 internal-linking methods, plus 50 meta-algorithms. All patent-inspired and clean-room. |

## Machines and topology (decided)

### Dell (everything)

* Linux, Intel Core i5-13500T (14 cores, AVX2 and AVX-VNNI), 16 GB RAM, 1 TB
  Samsung EVO SSD (OS drive), and a second Samsung EVO SSD with 870 GB free.
* Always on. Same network as the Windows PC (Wi-Fi now, Ethernet planned).
* Runs all Meanders services: the Spring Boot application, Postgres 19 with
  pgvector, OpenSearch, Kafka, Temporal, the model servers, the dashboard,
  backups, the XenForo test installation, and the self-hosted GitHub Actions
  runner.
* All builds happen here. Every build cache, build output, package store, temp
  folder, and runner workspace lives on the second SSD, never on the OS drive.

### Windows PC (thin)

* Windows 11, 16 GB RAM, RTX 3050 6 GB, 56 GB free. Also used for other creative work.
* Runs only: a browser window for the dashboard (installable as an app from
  Edge), the Claude desktop app with the seo-cluster-writer plugin, Claude
  Code in a terminal, and Antigravity.
* Meanders uses no meaningful disk, RAM, or CPU here, so it never competes
  with other creative work.

### Future GPU worker

* Any machine with an NVIDIA GPU (including the Windows PC) can later run a
  Meanders GPU worker that registers with the Dell, advertises capabilities,
  and leases GPU jobs (neural fine-tuning, the 4B reranker in daily use,
  two-tower and graph neural network training). Until then those jobs are
  deferred or run in reduced CPU form.

### Scale-out

* Workers on extra machines register with the Dell, advertise capabilities
  (CPU or GPU, free memory), and lease jobs.
* Jobs are leased, checkpointed, and idempotent, so a lost worker never causes
  duplicate work.
* Traffic between machines is encrypted, with firewall rules.

## How Claude writes content with Meanders (decided)

* Meanders exposes its tools through Spring AI's MCP server (Streamable HTTP)
  on the Dell, protected by Spring Security (API key or OAuth). The HTTP
  transports are unauthenticated by default, so this is mandatory.
* **Claude Code** on Windows connects directly to the Dell's MCP endpoint over
  the home network.
* **Claude desktop app** (where the plugin runs) connects through a small local
  bridge on Windows. Open: use the ready-made `mcp-remote` bridge (needs
  Node.js on Windows, about 100 MB) or a dedicated small bridge.
* **claude.ai in a web browser** can't reach the home network, so writing that
  uses Meanders happens in the desktop app or Claude Code.
* The plugin is then updated to use Meanders' tools for candidates, duplicate
  checks, and the ledger, replacing the Claude Sheet and browser search.

## Technology decisions

| Concern | Decision | Rejected and why |
|---|---|---|
| Language and framework | Java (current LTS), Spring Boot, Spring Modulith | C# and WinUI (revision 1; replaced when everything moved to the Dell). |
| Concurrency | Virtual threads for network and database waits | |
| Start-up and RAM | Java AOT cache and class-data sharing. Native images only for small tools (ML native libraries complicate them). | |
| Database | PostgreSQL 19, system of record (ledger, settings, features, experiments, audit). Row-level security on every table. One schema per module. Flyway migrations. | |
| Search | OpenSearch: dense vectors, BM25 keyword search, and hybrid search. Also the store for logs and traces. | |
| pgvector | Open: recommend no duplicate vector store; keep vectors in OpenSearch only, unless the specification shows a need for pgvector. | |
| Messaging | Kafka (KRaft mode, single node, tuned memory). Spring Modulith publishes module events to Kafka. Event schemas live in the repository with compatibility checks in CI. | NATS (superseded). |
| Outbox | Spring Modulith event publication registry. | |
| Workflows | Temporal (Java SDK) for orchestration. Spring Batch for heavy chunked batch steps with restart. | Airflow (Python). Spring Cloud Data Flow (no longer open source). Kestra (RAM). |
| Cache | Caffeine through Spring caching. Postgres locks (for example ShedLock). Valkey only if a shared cache is ever proven necessary. | Redis (not needed; licensing changed). |
| Knowledge graph | Postgres tables plus JGraphT graph algorithms. | Apache AGE (PG19 support was beta; open to revisit now that everything runs on Linux). |
| Ranking | XGBoost4J (LambdaMART-style ranking). | |
| Hyperparameter tuning | Clean-room TPE (the published method behind Optuna) in Java. | Optuna (Python). |
| Model serving | llama.cpp `llama-server`, CPU build, as a managed process. | |
| Other inference | ONNX Runtime (Java) for GLiNER and classifiers. Deep Java Library for neural network work. | |
| NLP | Apache OpenNLP plus GLiNER zero-shot NER through ONNX Runtime. | spaCy (Python). Stanford CoreNLP (licence). |
| Classic ML | Tribuo. | Smile 3+ (licence). |
| Vector math | Java Vector API (SIMD) where hot paths need it. | |
| Agent access | Spring AI MCP server (Streamable HTTP). | |
| Policy engine | Open Policy Agent for content rules, link limits, and MCP permission tiers. | |
| Feature flags | OpenFeature. | |
| Build | Gradle with version catalogs and dependency locking. Node plugin builds the frontend inside the same Gradle build. Composer for the add-on. | Maven. Bazel. |
| Releases | JReleaser (versioning, signing, SBOMs, changelogs), conventional commits, SLSA provenance with Sigstore. | |
| Secrets | Encrypted settings files (SOPS with age keys) and the Linux keyring. | A heavyweight secrets server (RAM). |
| Backups | pgBackRest with point-in-time recovery. | |

### Models (decided)

* **Embedding:** Qwen3-Embedding-0.6B. 1024 dimensions natively, never
  truncated. Instruction-aware queries. CPU through llama.cpp.
* **Daily reranker:** Qwen3-Reranker-0.6B on CPU.
* **4B reranker:** Qwen3-Reranker-4B (quantized) only in overnight batches on
  CPU, and in daily use once a GPU worker exists. Overnight runs must stay
  inside the 12 GB cap, so schedule them when other heavy jobs are idle.
* **NER:** GLiNER-family zero-shot model through ONNX Runtime.
* **Sparse model (SPARSEUP v2) and late interaction (LateOn):** later, only if
  evaluation shows they beat OpenSearch BM25 plus the reranker.

### RAM budget on the Dell (decided: 12 GB cap)

| Part | Estimate |
|---|---|
| Postgres 19 | 1.5 to 2.5 GB |
| OpenSearch | 1.5 to 2.5 GB |
| Kafka | 1 to 1.5 GB |
| Spring Boot application | 1 to 2 GB |
| Temporal | 0.3 to 0.5 GB |
| Models (0.6B embedding, 0.6B reranker, GLiNER) | 1.5 to 2 GB |
| **Total** | **about 6.8 to 11 GB** |
| Overnight 4B reranker | +2.5 to 3.5 GB, scheduled |
| XenForo test forum, only while testing | +0.5 to 1 GB |
| Builds, only while building | +1 to 3 GB (Gradle, Node) |

The specification must define memory limits per service (JVM heap, OpenSearch
heap, Kafka heap, Postgres buffers) and a scheduler that keeps overnight jobs,
tests, and builds from overlapping past the cap.

## Frontend (decided)

| Concern | Choice |
|---|---|
| Language | TypeScript, strictest settings |
| Framework | React (current major at spec time) with the React Compiler |
| Build | Vite, static output served by Spring Boot |
| Package manager | pnpm, store on the Dell's second SSD |
| API contracts | OpenAPI generated from Spring, then a typed client (openapi-typescript or Orval) |
| Routing | TanStack Router |
| Server data | TanStack Query |
| Local state | Zustand |
| Forms | React Hook Form + Zod |
| Accessible components | React Aria |
| Styling | CSS Modules with design tokens (Style Dictionary) |
| Large tables | TanStack Table + TanStack Virtual |
| Charts | Apache ECharts |
| Link graph view | Sigma.js |
| Live progress | Server-Sent Events from Spring |
| Telemetry | OpenTelemetry web SDK |
| Text formatting | FormatJS (react-intl), US English, ready for other locales |
| Architecture | Code organized by feature, mirroring the backend modules, with boundaries enforced by dependency-cruiser |

No server-side rendering and no Next.js: the dashboard sits behind Spring
Security on the home network, and a Node server would cost scarce RAM.

## Design (decided)

* **Direction:** BBC GEL × GOV.UK Design System × Kraken, light theme only.
  Clarity, accessibility, and calm over decoration.
* **Borrow principles and patterns, never branding:**
  * GOV.UK: error summaries, step-by-step flows, plain-language guidance,
    form patterns, and its accessibility standard.
  * BBC GEL: typographic scale, cards, and responsive grid.
  * Kraken: the light color palette feel.
* **Never** use GOV.UK, BBC, or Kraken names, logos, crowns, or typefaces.
  GDS Transport and BBC Reith are restricted or proprietary; choose an open
  font with a similar feel.
* Point-and-click for beginners. Every setting also exposed through MCP.
* **Tooltips everywhere:** what it does, pros and cons, and the recommended
  setting, generated from the settings source.
* Real-time progress bars for every operation, with ETAs and clear cancel
  behavior.
* An error center with "copy diagnostics" for agents.
* A reduced-motion setting.
* **Dashboard pages:** overview, pages, topic groups, opportunities, link
  graph, internal-link suggestions and acceptance rates, tuning and
  experiments, model hub, runs and logs, health, and settings.

## Proposed modules (open: refine in the specification)

Each module needs: purpose, public contract, data it owns, events it publishes
and consumes, settings, MCP tools, and tests. Spring Modulith verification and
architecture tests enforce boundaries.

1. Web dashboard (React).
2. Settings and profiles (single source for defaults, limits, tooltips, and
   MCP tools).
3. Model hub.
4. Storage and drives.
5. Ingestion: XenForo (API, webhooks, catch-up sync).
6. Ingestion: Google (Search Console, GA4) and DataForSEO.
7. Text processing and NLP.
8. Embedding and indexing.
9. Retrieval (dense, keyword, hybrid, through OpenSearch).
10. Knowledge graph.
11. Link graph.
12. Content methods engine (200 methods).
13. Internal-linking methods engine (200 methods).
14. Meta-algorithms and autotuning (50 meta-algorithms).
15. Ranking and learning (model registry, feature store, experiments).
16. Ledger and planning (autopilot logic ported from the plugin).
17. Policy engine.
18. XenForo bridge (suggestion delivery, feedback intake, health).
19. MCP toolkit.
20. Jobs, workflows, and scheduling (Temporal, Spring Batch, Kafka, resource
    scheduler, compute-backend interface).
21. Observability and audit.
22. Backup, restore, and release.
23. Security and secrets.

## Ranking and learning pipeline (decided direction)

Based on published industry methods, implemented clean-room:

1. **Candidate generation:** OpenSearch dense and keyword retrieval,
   knowledge-graph entity overlap, link-graph neighbors, and GA4
   co-visitation (item-to-item relatedness). Two-tower retrieval models are
   deferred until a GPU worker exists.
2. **Rescoring:** Qwen3-Reranker-0.6B; the 4B reranker overnight.
3. **Final ranking:** LambdaMART (XGBoost4J) over features such as relevance,
   the destination's need for links, graph position, anchor fit, Search
   Console signals, and entity coverage.
4. **Business rules:** diversity (maximal marginal relevance), link limits,
   cooldowns, and content policy.
5. **Learning on CPU:** LambdaMART retraining, small trained models on top of
   fixed embeddings, unbiased learning-to-rank with position-bias correction,
   exploration (contextual bandits), active learning, and continual learning
   with drift checks.
6. **Deferred to a GPU worker:** contrastive fine-tuning of embeddings,
   reranker fine-tuning, distillation (4B to 0.6B), two-tower training, and
   graph neural networks.
7. **Champion and challenger:** new models run in shadow mode and replace the
   champion only after passing the release gates.

## Autotuner (decided)

The autotuner adjusts ranking weights, model settings, thresholds, and method
weights from Search Console and GA4 outcomes. Outcomes are slow (weeks), noisy,
and confounded by seasons, Google updates, and news spikes, so it works in four
layers.

### What it measures (weighted score, configurable)

* **Search Console:** impressions, clicks, and average position of linked and
  supported pages, before and after.
* **GA4:** engagement rate, engaged time, pages per session, and clicks on
  Meanders-placed internal links.
* **Add-on decisions:** accept rate, and rejections by reason.

### How it tunes

* **Offline:** weekly TPE search over ranking weights and model settings
  against held-out data (nDCG@10 and Precision@6), starting from the "Ultra"
  profile.
* **Online:** split **pages, not visitors**, into test and control groups.
  Estimate lift with difference-in-differences or a clean-room Bayesian
  time-series model after 4 to 8 weeks.
* **Bandit allocation:** configurations that are winning gradually receive
  more link placements (Thompson sampling).

### Guardrails

* Hard minimums and maximums on every setting, and a maximum change per cycle.
* Minimum sample sizes and statistical significance before any promotion.
* Freeze during Google core updates. Ignore spiking pages.
* Automatic rollback if key measures drop. Owner approval for large changes.
* Data lag: Search Console ranges end 3 days back, GA4 ranges 1 to 2 days back.

### What the owner sees

* Every tuned version in the model registry with experiment results, a "why
  this changed" explanation, and one-click rollback.

### Prerequisite (day one)

* The add-on must tag every placed link so GA4 records clicks on it as a
  custom event. Tracking starts on day one, because the tuner can only learn
  from recorded history.

## NLP techniques (decided: all 28)

Understanding content:

1. Zero-shot entity recognition.
2. Zero-shot relation extraction.
3. Entity linking to Wikidata through a filtered local subset or cached
   lookups (the full dump doesn't fit).
4. Neural coreference resolution.
5. Embedding-based keyphrase extraction.
6. Embedding-based topic modeling (clustering with topic labels).
7. Semantic segmentation of long posts at topic shifts.
8. Late chunking (embed the whole 8k-token post, then pool per chunk).
9. Claim and fact extraction (feeds the information gain audit).
10. Question detection and answer-post detection.
11. Language identification (English and the audience's main regional language).

Retrieval and matching:

12. Binary-quantized first pass, then rescoring at full 1024 dimensions.
13. Query and term expansion.
14. Late-interaction rescoring of top candidates (later).
15. Multilingual and cross-lingual matching.
16. Near-duplicate detection with MinHash and SimHash (SIMD on CPU).
17. Query intent classification for Search Console queries.

Link placement:

18. Best-sentence selection in the source post.
19. Anchor selection from words already in that sentence.
20. Site-wide anchor diversity scoring.
21. Extractive snippets for the add-on.

Safety and quality:

22. Toxicity and adult-content classification.
23. Personal-data detection.
24. Text quality scoring.
25. Score calibration.

Learning:

26. Contrastive fine-tuning on accept and reject pairs (GPU worker).
27. Distillation from 4B to 0.6B reranker (GPU worker).
28. Continual learning with drift checks.

Some of these models run slowly on CPU. The specification must state which
run online, which run in overnight batches, and which wait for a GPU worker.

## Knowledge graph (decided direction)

* **Nodes:** forum pages, posts, Search Console queries, topics, entities
  (people, products, gear, concepts, places), written articles, and sources.
* **Edges:** page mentions entity, query lands on page, entity relates to
  entity, article supports page, page links to page.
* **Uses:** entity coverage and information gain, cannibalization by entity
  overlap, link suggestions by shared entities, topic maps, and next-question
  prediction.

## Methods and meta-algorithms (decided)

* **200 content methods** in 20 families of 10.
* **200 internal-linking methods** in 20 families of 10.
* **50 meta-algorithms** that tune and adjust the methods, with a hierarchy,
  priorities, and cooldowns so they don't undo each other.
* **Every method is patent-inspired and clean-room.** Verify each patent
  (title, number, what it actually covers, status) from primary sources before
  it enters the specification. Label methods "inspired by", never "Google
  ranking factor". Never state that a search engine uses a patent.
* Each method is a plug-in with a standard interface, its own settings, tests,
  telemetry, and a feature flag.
* **Don't start the patent research until the owner says so.**

### Existing methods to port from the plugin

* Information gain audit (consensus, thin, and site-owned claims; gain claims;
  thresholds; gain ratio; placement).
* Rule checker (structure, length, paragraphs, headings, opening sentence,
  links and anchors, bold count, punctuation, ending, banned words and
  patterns, rhythm, reading level).
* Natural keyword rewriting.
* Ranking craft (SERP format, entity coverage, snippet targeting, variety,
  content safeguards).
* Autopilot rules (tiers, link pacing, support rounds, topic rotation, anchor
  rotation, canonical URLs, edge cases).

## XenForo add-on (decided)

* **Platform:** XenForo 2.3.14, PHP.
* **Flow:**
  1. Meanders pushes suggestion batches to the add-on's API endpoints, signed
     so only Meanders can send them.
  2. The ACP lists each suggestion: source post snippet (anchor highlighted in
     its sentence), destination title and snippet, relevance score, and "why"
     signals.
  3. The owner accepts, rejects (with a reason code), or edits the anchor.
  4. On accept, the add-on inserts the link into the post BBCode with a
     reversible edit record. Never inside quotes, code blocks, or signatures,
     and never twice to the same destination in one post. Every placed link
     carries the GA4 tracking tag (see [Autotuner](#autotuner-decided)).
  5. Every decision is stored and sent to Meanders as training data.
* **Health panel:** ACP page and dashboard widget showing connection to
  Meanders (last sync, signature checks, versions), pending suggestions and
  pending feedback, recent errors, compatibility (XenForo, PHP, add-on
  versions), and cron and job status, in green, amber, or red. Meanders reads
  the same data through a status endpoint.
* **Testing:** a password-protected XenForo 2.3.14 test installation on the
  Dell (PHP 8.x, MariaDB, nginx), home network only, with an anonymized copy
  of the {SITE_DOMAIN} database and development mode on. The XenForo licence
  allows one test installation if it's password protected and limited to the
  owner and staff.
* **PHP quality gates:** PHPStan (max level), Psalm taint analysis,
  PHP_CodeSniffer (PSR-12 plus XenForo conventions), PHP-CS-Fixer, Deptrac,
  PHPMD, PHPUnit with PCOV, Infection, `composer audit`, Roave Security
  Advisories, Rector, and template escaping checks.
* **End-to-end tests:** Playwright against the test forum.

## Integrations (decided)

* Google Search Console and GA4 APIs with OAuth, run by Meanders on the Dell.
  Store history locally from day one (Search Console keeps 16 months).
* XenForo REST API and webhooks. Meanders on the Dell is always on, so
  webhooks are received directly when the Dell can receive them; the
  specification must decide how the forum server reaches the home network
  safely (a relay or a pull-based catch-up).
* DataForSEO. Ownership between the plugin and Meanders is open.

## MCP toolkit (decided)

* Claude (both accounts), Claude Code, and Antigravity connect to the same
  Meanders instance.
* Agents can inspect, tune, fine-tune, and enhance everything while it runs.
* Required safeguards: hard limits on every setting, dry-run preview,
  versioned settings with rollback, audit log of every change, permission
  tiers (read, tune, dangerous actions need owner approval) enforced through
  Open Policy Agent, version checks against concurrent edits, and topic and
  page reservations so two agents never pick the same work.

## Model hub (decided)

* Works like LM Studio, inside the dashboard: browse, download (resumable,
  checksummed), swap the active model per role, and delete models on the Dell.
* Shows size, RAM fit (and VRAM fit for a future GPU worker), licence, and
  role.
* Changing the embedding model warns the owner and runs a pausable background
  re-embedding job with vector versioning.

## Runtime behavior (decided)

* Services run on the Dell. Heavy jobs run when the owner starts them or on
  schedules the owner sets.
* **Checkpoint, pause, and resume** for every long job.
* **Performance targets:** p50 and p95 latency targets per operation, tracked
  with OpenTelemetry. Benchmarks in CI fail on regressions.
* **Memory:** 12 GB hard cap on the Dell through service limits (systemd and
  cgroups), with per-service limits and a resource scheduler.

## Release gates (decided, with open points)

Releases ship with no manual QA. Seven automated checks must pass:

1. Every feature proven to work (full automated test suites).
2. nDCG@10 of at least 0.95 on top-10 ranking order.
3. Precision@6 matching or beating the current champion model.
4. Safety rules intact.
5. Finished artifacts digitally signed.
6. and 7. Open: the specification proposes two more (for example performance
   regression and security scans) for approval.

Open: nDCG@10 of at least 0.95 needs a labeled evaluation set that doesn't
exist yet. Propose how to build it from Search Console, GA4, and add-on
decisions, and an interim gate (no worse than champion, plus a floor).

## Quality gates (decided)

Build-time checks run on every change. All of the owner's required checks,
verbatim:

* Bugs
* Defects
* Bad paths
* Long files
* Messy code
* Data safety
* Code smells
* Missing tests
* Spaghetti code
* Long functions
* Inefficient code
* Broken contracts
* Hardcoded things
* Undefined behavior
* Network calls timeout
* Separation of concerns
* Unclear handoff state
* Security vulnerabilities
* Performance regressions
* Memory issues plus OOM risks
* Backward compatibility breaks
* Schema or data integrity risks
* Concurrency and Race Conditions
* Dead code and cruft accumulation
* Caching correctness and stale data risks
* Localization and Accessibility (i18n/a11y)
* Admin, operator, and support workflow gaps
* Code that lacks principles of DRY and KISS
* Code duplication and maintainability smells
* Modified Condition/Decision Coverage of 100%
* API versioning and backward compatibility breaks
* Tests that execute code without proving behavior
* Generated code or vendored code accidentally edited
* Database tables must have a Row-Level Security (RLS)
* Does the system stay consistent when things gets messy
* Unbounded queues, buffer overflows, and task starvation
* XSS, CSRF, CORS, SSRF, SQL injection, command injection
* Backup, restore, rollback, and disaster recovery assumptions
* Transaction safety, partial writes, and idempotency failures
* Loading, empty, error, retry, offline, and unsaved-change states
* Cache invalidation, stale data, and permission-aware caching failures
* Test data that is unrealistic, stale, or unable to catch production bugs
* Queue, worker, webhook, retry, timeout, and dead-letter handling problems
* Timezone, DST, date, currency, number-format, Unicode, casing, and locale
  bugs
* Missing indexes, N+1 queries, bad queries, slow queries, and pagination
  problems
* Secrets leakage in source, logs, tests, docs, build output, and frontend
  bundles
* Error swallowing (e.g., silent failures, catching exceptions without
  handling or logging)
* Deployment dependencies (e.g., missing environment variables, unapplied
  database migrations)
* Inconsistent naming, misleading comments, stale documentation, and unclear
  ownership boundaries
* Observability gaps (e.g., missing critical logging, fault-tolerant, error
  tracking, or telemetry)
* Good software architecture principles, good design patterns plus good
  modular monolith principles
* Logging of sensitive data, missing audit trails, weak alerts, alert fatigue,
  and missing SLO coverage
* Frontend state management bugs, memory leaks, dangling listeners,
  subscriptions, timers, and resource leaks
* Hidden coupling through globals, settings, singletons, monkey patches,
  circular imports, and shared mutable state
* Responsive layout, browser compatibility, keyboard navigation, focus order,
  ARIA, contrast, and screen reader issues
* Platform or environment incompatibilities (e.g., using unsupported APIs
  without polyfills, OS-specific file path formatting errors)
* Flaky tests, weak assertions, missing mutation tests, missing contract
  tests, missing integration tests, and missing end-to-end tests
* Coverage 100%, missing meaningful assertions, missing branch coverage,
  missing mutation coverage and missing contract coverage

Notes for the specification:

* As far as known, no mature MC/DC coverage tool exists for Java. 100% MC/DC
  and 100% mutation coverage are realistic for core logic (ranking, ledger,
  methods, data safety). Propose the approach for the rest.
* NASA coding rules were written for C. Propose an adapted Java and
  TypeScript rule set, enforced by tooling.
* Row-level security applies to every Postgres table.

### Tools per language (decided direction)

* **Java and Spring:** Spotless with google-java-format, Checkstyle (Google
  rules), Error Prone with NullAway, SpotBugs with FindSecBugs, PMD, Spring
  Modulith verification and generated documentation, ArchUnit, JUnit,
  AssertJ, Mockito, JaCoCo, PIT mutation testing, WireMock, Spring Cloud
  Contract or Pact, JMH, Gatling, OWASP Dependency-Check, CycloneDX, Renovate,
  CodeQL, Spring Boot Actuator, Micrometer with OpenTelemetry, Resilience4j,
  springdoc-openapi. SonarQube self-hosted is out (RAM).
* **TypeScript and React:** ESLint with typescript-eslint strict type-checked
  rules, React Hooks and jsx-a11y rules, Prettier, dependency-cruiser, knip,
  Vitest with React Testing Library and MSW, Playwright (end-to-end and
  visual), Storybook with its accessibility add-on, axe-core, Lighthouse CI,
  Stryker, size-limit, `pnpm audit`.
* **PHP:** see [XenForo add-on](#xenforo-add-on-decided).
* **All:** secret scanning with push protection, dependency review, SBOMs,
  locked dependencies, signed provenance, fuzz testing of every parser of
  outside data.
* **Test databases:** open: Docker Engine on the Dell's Linux (data on the
  second SSD) for Testcontainers, or embedded Postgres for tests.

## Quality gate tiers (decided)

Every gate hard-blocks. Gates are tiered by speed and scope, as in enterprise
pipelines: fast checks on every commit, broader checks before every push, the
full suite after every push to `main`, and the heaviest checks before every
release. Each tier also runs everything in the tiers before it.

### Enforcement

* **Hook manager:** Lefthook (a single binary, no Python) runs the commit,
  commit-message, and push hooks.
* **Agents can't bypass hooks.** Claude Code hooks in `.claude/settings.json`
  block any command containing `--no-verify`, `--force`, `-f` on push, or
  history rewrites of `main`. `AGENTS.md` gives Antigravity the same rule.
* **Proof of gates.** The commit hook adds a trailer recording the gate
  version and result (for example `Gates-Passed: commit@<version>`). The push
  hook checks every outgoing commit has it.
* **Server side.** github.com can't run pre-receive hooks, so tier 3 is the
  server-side backstop: if a commit reaches `main` without its trailer, or
  fails tier 3, the pipeline turns `main` red and opens an automatic revert
  commit. No other work lands until `main` is green.
* **Releases** only run from the release pipeline on a green `main`. Tags are
  protected, and the pipeline refuses to tag, sign, or publish unless every
  tier 4 gate passes.

### Tier 1: commit (target under 60 seconds, changed files only)

* Formatting: Spotless (google-java-format), Prettier, PHP-CS-Fixer.
* Long files (400 lines), long lines (80 characters), long functions.
* Linting on changed files: Checkstyle, PMD quick rules, ESLint, PHPStan.
* Hardcoded values, inconsistent naming, misleading comments (custom rules).
* Generated or vendored code accidentally edited.
* Secrets leakage in the staged diff (gitleaks).
* OS-drive paths in any build or cache setting.
* Unit tests of the affected modules.
* Documentation: Vale with the Google style package, markdownlint, link
  checks (lychee) on changed docs.
* Commit message: conventional-commit format, and the record of the nine
  mandatory reviews.

### Tier 2: push (target under 10 minutes, whole repository)

* Full compile with Error Prone and NullAway; SpotBugs with FindSecBugs; full
  PMD; full ESLint with type-checking; full PHPStan and Psalm taint analysis.
* All unit tests and integration tests (Postgres, OpenSearch, Kafka,
  Temporal test instances).
* Architecture: Spring Modulith verification, ArchUnit, dependency-cruiser,
  Deptrac (separation of concerns, hidden coupling, circular dependencies,
  modular monolith rules).
* Coverage thresholds: line and branch, 100% on core logic; MC/DC approach as
  defined in the specification.
* Contract tests; OpenAPI and Kafka schema backward-compatibility checks;
  API versioning rules.
* Database: Flyway migrations on a fresh database, row-level security on
  every table, missing-index and N+1 checks on the query test suite.
* Duplication (DRY), complexity (KISS), dead code (knip and unused-code
  rules), code smells.
* Accessibility checks in component tests (axe-core); i18n checks (no
  hardcoded user-facing text, locale-safe formatting).
* Dependency vulnerability check against a locally cached database.

### Tier 3: trunk (after every push to `main`, target under 45 minutes)

* Clean-room rerun of tiers 1 and 2 on the CI runner.
* Incremental mutation testing (PIT, Stryker, Infection) on changed code.
* End-to-end and visual tests (Playwright), including loading, empty, error,
  retry, offline, and unsaved-change states.
* Performance benchmarks (JMH) against the stored baseline; p50 and p95
  regression limits.
* Memory and OOM checks under the 12 GB budget.
* CodeQL, short fuzzing runs, secret scanning of the whole history delta.
* Queue, worker, retry, timeout, and dead-letter tests; concurrency and race
  tests; transaction, partial-write, and idempotency tests.
* Timezone, daylight saving, date, currency, number-format, Unicode, casing,
  and locale tests.
* Observability checks: required logs, metrics, traces, audit events, and no
  sensitive data in logs.

### Tier 4: release (hours allowed, blocks tagging and publishing)

* Full mutation testing; full fuzzing; flaky-test detection (repeat runs).
* Load and capacity tests (Gatling); SLO and error-budget checks.
* Ranking gates: nDCG@10, Precision@6 against the champion, safety rules.
* Upgrade path: migrate a copy of the previous release's data; backward
  compatibility suite for APIs, events, and settings.
* Backup, restore, rollback, and disaster recovery drill on a scratch copy.
* Fault injection (Resilience4j and test harnesses): does the system stay
  consistent when things get messy.
* Full accessibility audit (Lighthouse CI, axe end-to-end, keyboard and focus
  order, contrast); frontend performance budgets (Core Web Vitals, bundle
  size).
* Full security scans (OWASP Dependency-Check, licence compliance), SBOM
  (CycloneDX), signed provenance (Sigstore), artifact signing (JReleaser).
* Deployment dependencies: environment variables, secrets, and migrations
  verified on a staging copy.
* Documentation: no stale docs, every setting has a tooltip, changelog
  generated, ADRs current.
* The two remaining release gates proposed by the specification.

### Gate placement for the owner's full list

The specification must place every item of the owner's quality gate list in
the earliest tier that can check it reliably, and show the mapping in a
table. A gate may appear in several tiers (for example a quick version at
commit and a full version at release).

## Build system and caches (decided)

* Trunk-based: all work lands directly on `main`. GitHub settings must allow
  direct pushes to `main` while blocking force-pushes and deletion.
* Gradle (version catalogs, dependency locking) builds backend and frontend.
  Composer builds the add-on. No Bazel.
* Every build cache and output lives on the Dell's second SSD: Gradle caches
  and build folders, the pnpm store, Node caches, Composer caches, temp
  folders, and the GitHub Actions runner workspace.
* A build check fails if any of these paths resolves to an OS drive.
* The Windows PC builds nothing.

## Mandatory review skills (decided)

Every change runs these reviews before it's committed to `main`, as Claude
Code skills and subagents under `.claude/` and as Antigravity skills
referenced from `AGENTS.md`:

1. Code review.
2. Performance review.
3. Architecture review.
4. Security review.
5. Test-driven development review.
6. Logging and observability review.
7. Quality assurance review.
8. Documentation review.
9. Adversarial review by a subagent that didn't write the change.

No change is committed to `main` until every review has run and passed.
The commit gate checks for the review record (see
[Quality gate tiers](#quality-gate-tiers-decided)).

## Documentation standard (decided)

* Writing follows the Google developer documentation style guide.
* Specifications use Google-style design documents: context, goals and
  non-goals, design, alternatives considered, and cross-cutting concerns
  (security, privacy, testing, observability, rollout).
* Docs live in the repository as Markdown, versioned with the code.
* Architecture decision records for every significant decision.

## Gaps to cover in the specification (decided: all 96)

### Product and evaluation

1. First release scope.
2. Real success measure (Search Console clicks and impressions gained).
3. Labeled test set for nDCG@10 and Precision@6.
4. Shadow mode for new models.
5. Publishing path (manual or XenForo API) and approval.
6. Licences and clean-room records.

### Live tuning through MCP

7. Hard limits on every setting.
8. Dry-run preview.
9. Versioned settings with rollback.
10. Audit log of every change.
11. Permission tiers for agent tools.
12. Concurrent agent edits.
13. Meta-algorithm conflicts (hierarchy, priorities, cooldowns).
14. Tuning on noisy data (sample sizes, hold-out, significance).

### Data and integrations

15. Google OAuth for a server on a home network, token refresh, revoked
    access.
16. API quotas and rate limits.
17. Search Console limits (16 months, anonymized queries, row caps).
18. XenForo edge cases (initial import, edits, moves, deletions,
    permissions).
19. Webhooks from the forum server to the home network.
20. DataForSEO ownership between plugin and Meanders.
21. Migration from the Claude Sheet ledger, and plugin switch-over.
22. Data retention and pruning.

### Storage

23. Placement rules per data type across the Dell's two SSDs.
24. Drive identity by volume or filesystem ID.
25. Drive failure or full disk mid-job: safe pause, no corruption.
26. Resumable move wizard between drives.
27. Encryption at rest for sensitive data and backups.
28. Free-space alerts, and backups never on the same drive as the data.

### Architecture

29. Module boundaries enforced by Spring Modulith verification and ArchUnit.
30. Method plug-in format, versioning, and live loading.
31. One schema per module, migration ordering.
32. Process isolation for native libraries (llama.cpp, ONNX Runtime), so a
    native crash can't take down the application.
33. Compute-backend interface and GPU worker compatibility checks.
34. Temporal storage, RAM, and workflow determinism rules.
35. Multi-machine discovery, identity, version skew, clock sync.
36. One settings source generating defaults, profiles, validation, MCP tools,
    and tooltips.

### Updates and releases

37. Service updates on the Dell with automatic rollback.
38. Signing of all release artifacts, including the Windows MCP bridge if one
    is built.
39. Database migrations during updates with automatic backup first.
40. Vector versioning and background re-embedding.
41. Evaluation runs (nDCG@10, Precision@6) on the Dell runner, and GPU
    checks once a GPU worker exists.
42. Telemetry stays on the home network.

### Interface

43. GEL × GOV.UK × Kraken design system with accessible contrast and an open
    font.
44. Tooltip content for every setting, from the settings source.
45. Progress bars with ETAs and cancel behavior.
46. Notifications for finished runs and errors (browser and optional email).
47. First-run setup wizard (connect Google, XenForo, models, storage).
48. Error center and "copy diagnostics".
49. Reduced-motion option.

### Operations and quality

50. Backup schedule with test restores.
51. Observability within the RAM budget, p50 and p95 targets.
52. Realistic anonymized test data, refreshed regularly.
53. Secrets handling, MCP access tokens, encrypted machine-to-machine
    traffic.
54. DataForSEO spending caps.
55. One content policy enforced centrally (the plugin's exclusions).
56. Coordination between build agents on a shared trunk (decision records,
    module ownership, small commits, rebase before push, conflict handling,
    task board).

### Trust and explainability

57. "Why this?" for every recommendation (clean-room tree explanations).
58. Reproducibility (model versions, seeds, data snapshots, settings
    version).
59. Data lineage for every dashboard number.

### ML platform

60. Model registry.
61. Feature store with training and serving parity.
62. Experiment tracking in Postgres.
63. Drift detection.
64. Interleaving evaluation of rankers.
65. Owner feedback as training labels.

### Product structure

66. Domain model and glossary.
67. Multi-site readiness (site identifier everywhere).
68. Declarative policy engine.
69. Feature flags for methods, families, and meta-algorithms.
70. Open import and export (Parquet, CSV, JSON, documented API).
71. Privacy: mirror XenForo deletions, support deletion requests.

### Reliability

72. Recovery point and recovery time objectives.
73. Service-level objectives and error budgets.
74. Load and capacity tests.
75. Fault injection (Resilience4j and test harnesses).

### Security and supply chain

76. Threat model per module.
77. SBOM per release.
78. Locked dependencies.
79. Signed build provenance.
80. CodeQL and push-protected secret scanning.
81. Fuzz testing of all parsers of outside data.

### Enterprise additions

82. Java AOT cache and class-data sharing for start-up and RAM.
83. Virtual threads for network and database waits.
84. Spring Framework API versioning with OpenAPI-first contracts.
85. Kafka event schemas in the repository with compatibility checks in CI.
86. Outbox through the Spring Modulith event publication registry.
87. Point-in-time database recovery with pgBackRest.
88. pg_stat_statements and auto_explain for slow-query detection.
89. OpenFeature for feature flags.
90. Open Policy Agent for content rules, link limits, and MCP permissions.
91. Encrypted settings files (SOPS with age).
92. JReleaser, conventional commits, and SLSA provenance with Sigstore.
93. Frontend performance budgets (Core Web Vitals, bundle size) in CI.
94. WCAG 2.2 AA audit and an accessibility statement.
95. GOV.UK Service Standard as a product checklist.
96. Record of processing and a data protection impact assessment.

## Open questions

1. First release scope and phase order.
2. Which two release gates complete the seven.
3. Interim ranking gate until a labeled set exists.
4. How the forum server reaches the Dell for webhooks (relay or pull).
5. DataForSEO ownership: plugin, Meanders, or both with shared budgets.
6. Publishing articles: manual, or through the XenForo API with approval.
7. Names and scope of the 40 method families and 50 meta-algorithms (after
   the owner approves patent research).
8. How the owner's other project on a separate host relates to Meanders, to avoid
   duplicate systems and ledgers.
9. Windows MCP bridge: `mcp-remote` (Node.js) or a dedicated small bridge.
10. pgvector alongside OpenSearch, or OpenSearch only for vectors.
11. Apache AGE for the knowledge graph now that everything runs on Linux, or
    Postgres tables with JGraphT.
12. Test databases: Docker Engine on the Dell for Testcontainers, or
    embedded Postgres.
13. Open font choice for the design system.
14. Placement of runtime data versus backups across the Dell's two SSDs.

## Glossary

* **Autopilot:** the plugin mode in which Claude chooses and writes articles
  from Search Console data.
* **Champion and challenger:** the current production model and a candidate
  model competing to replace it.
* **Clean room:** writing a method from the published idea only, without
  copying claims, code, or wording.
* **Compute backend:** the interface that lets heavy jobs run on the CPU now
  and on a GPU worker later.
* **Family:** a group of 10 related methods.
* **Ledger:** the record of every article, linked page, and decision, used to
  prevent repeats.
* **Linked page:** the existing forum page an article or link supports.
* **Meta-algorithm:** an algorithm that tunes methods or other algorithms.
* **Method:** a single scoring, checking, or selection technique with its own
  settings and tests.
* **Ultra profile:** the highest-quality settings profile, the tuner's
  starting point.
