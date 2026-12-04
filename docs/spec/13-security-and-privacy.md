# Security and privacy

Status: Approved by the owner on 2026-12-03 (ADR-0094, ADR-0096)
Part: 13 of the Meanders specification
Related: [part 3](03-architecture.md), [part 5](05-data-and-integrations.md),
[part 10](10-xenforo-add-on.md), [part 11](11-mcp-toolkit-and-policy.md),
[part 22](22-operations-and-reliability.md),
[ADR-0002](../adr/0002-release-gates-six-and-seven.md),
[ADR-0004](../adr/0004-pull-based-forum-sync.md),
[ADR-0019](../adr/0019-license-and-site-privacy.md),
[ADR-0025](../adr/0025-enterprise-spring-apache-and-java-additions.md),
[handoff brief](../handoff-brief.md)

## Context

Meanders holds the owner's search data, forum content, tokens and keys, and it
accepts commands from agents. It runs on a home network, serves one owner and
reaches out to a forum server on the internet. The repository is public
(GPL-3.0-or-later), so it must never hold the owner's private details
(ADR-0019). Release gate 7 is security (ADR-0002). This part covers gaps 15
(token handling), 27, 53, 71, 76 to 81, 91, 96 and part 22 item 12.

## Goals and non-goals

### Goals

1. A threat model for every module, with controls and negative tests.
2. Secrets never in the repository, logs, tests, docs, build output or the
   front-end bundle.
3. A supply chain with locked dependencies, SBOMs, signed provenance and
   scanning.
4. Privacy by design: the forum's deletions are mirrored, and a record of
   processing exists.

### Non-goals

* A public attack surface. No port is opened to the internet.
* Defending against an attacker with root on the Dell. The design limits the
  damage and detects changes, but does not claim to stop a root attacker.

## Design

### Trust boundaries

1. The home network and the Dell: trusted for the owner, not for other devices.
2. The Compose network: services trust each other only through authenticated
   calls where they hold sensitive data.
3. The forum server: a separate party. Meanders calls out to it. Nothing there
   can call in.
4. Agents: authenticated clients, limited by tier (part 11).
5. Outside text (forum, web, Search Console queries): untrusted data.

### Secrets (gaps 53 and 91)

* **Encrypted settings.** SOPS with age encrypts the settings file that holds
  secrets and site details (ADR-0019). The age private key lives in the Linux
  keyring or in a file that only the service account can read, outside the
  repository, and the owner keeps an offline copy.
* **Decryption.** Compose reads secrets decrypted at start-up into container
  secrets (memory-backed files), never into the image or into plain
  environment variables that a diagnostic dump would show.
* **Tokens.** OAuth refresh tokens are encrypted in the database with a key from
  the keyring. MCP keys are stored hashed. The add-on signing key lives only in
  the encrypted file.
* **Rotation.** Every secret has a documented rotation procedure and a
  rotation reminder setting.
* **Scanning.** gitleaks runs on the staged diff (Tier 1), and secret scanning
  with push protection runs on the whole history delta (Tier 3).
* **Envelope encryption key rotation (Gap 184 / #88):** Stored OAuth refresh
  tokens and pgBackRest cipher secrets use envelope encryption (KEK wrapping
  per-record DEK) so rotating the KEK in Runbook 10 re-wraps DEKs atomically
  without re-authenticating Google/Bing OAuth tokens.
* **Offline break-glass recovery kit (Gap 176 / #80):** The `age` master key,
  pgBackRest cipher key, and printed Runbook 4 are stored in an offline escrow
  outside the Dell and verified during every quarterly Runbook 5 drill.
* **Leak checks.** A test seeds a canary secret and asserts that it appears in
  no log, trace, diagnostic bundle, error response or front-end bundle.

### Network and transport (gap 53)

* TLS on the application port with a certificate from a private authority,
  valid for the Dell's name, so no name is published. Browsers get the
  authority's root through the owner's own device setup. A public certificate
  for a name the owner controls is not used by default.
* Mutual TLS for workers on other machines, with certificates issued by the
  primary host and short lifetimes.
* Outbound calls to the forum use HTTPS with normal validation and a host-name
  check.
* A host firewall allows only the application port from the home network, SSH
  from the owner's devices, and nothing else inbound.

### Authentication and sessions

* A single owner account for the dashboard with a strong password and
  multi-factor authentication by authenticator app codes. A hardware key is an
  optional additional method. Sessions are short and renewable.
* Password and multi-factor recovery use time-limited single-use reset links,
  answers that do not reveal whether an account exists, rate limits and audit. A
  reset never removes multi-factor authentication. A recovery path works when
  the main application is down, and it never grants unauthenticated
  administration. Because there is one owner, the recovery path has two routes.
  The first is a command on the Dell that needs SSH access and the age key. The
  second works when the application is down and SSH is not at hand: offline
  single-use recovery codes (ADR-0029). A set has 10 codes of 20 characters each
  (settings `security.recovery_codes.count` and `security.recovery_codes.length`)
  (default, confirmed by the owner in ADR-0041). The owner sees the set once, at
  creation, and stores it offline. The system keeps only salted hashes. Each
  code works once and, like a reset link, never removes multi-factor
  authentication. Regeneration: the owner can create a new set at any time, which
  invalidates the old set, and the dashboard warns when fewer than 3 codes remain
  (setting `security.recovery_codes.warn_below`)
  (default, confirmed by the owner in ADR-0041). Every use and every regeneration is
  audited and raises a notice.
* Agent keys are covered in part 11.

### Authorization and row-level security

* Every table has row-level security by `site_id`, and no
  application role is a superuser or bypasses RLS.
* One database role per module and schema (part 3). Cross-schema access is
  denied.
  The application keeps one connection pool and switches to the module's role
  with `SET LOCAL ROLE` at the start of each transaction, together with the site
  scope below, so the roles add no connections to the budget of part 4.
* The application sets the scope with `SET LOCAL` at the start of each
  transaction from the `ScopedValue`. A missing scope fails closed, including
  on pooled connections. Tier 2 tests check this on every table.

### Threat model per module (gap 76)

Each module has a threat table in its own spec section. The shared threats and
controls are below, extended from part 22 item 12. Each row names the earliest
tier that runs its negative test. The "RLS bypass" and "Diagnostic leak" rows
only point to the sections that state those requirements, so each requirement
has one home.

| Threat | Control | Negative test | Tier |
|---|---|---|---|
| Forum or web text carries instructions | Text is data. Crawled text is never passed to a tool as an instruction. Sessions reading raw forum text set `untrusted_text_read`, blocking live MCP mutations unless issued from a clean session or confirmed via Async Approval Inbox (ADR-0094) | Planted instruction text changes nothing and tainted mutation calls fail closed | 2 |
| SSRF through the crawler or a submitted URL | Fixed origin allowlist, no private or loopback addresses, safe redirect handling, Tika resource limits | Loopback, private range and redirect injection are rejected | 2 |
| Replay or spoof of a suggestion | Signing, body limit, nonce, timestamp window, re-read of committed state (part 10) | Duplicate and spoofed requests change nothing | 2 |
| RLS bypass | See Authorization and row-level security | Missing scope fails closed | 2 |
| Stale worker overwrite | Fencing tokens (part 22 item 2) | A late worker cannot replace a newer result | 3 |
| Diagnostic leak | See Secrets (leak checks) and part 12 (Error center) | A seeded secret is absent from logs and bundles | 3 |
| Resource exhaustion | Bounded sizes, fair queues, deadlines | A huge input and a retry storm stay bounded | 3 |
| Container escape through the CI runner | The runner never mounts the host Docker socket | The runner has no socket | 2 |
| Malicious model file | Checksums, size limits, models run in a container with no network | A model with a bad checksum is refused | 2 |
| Malicious dependency | Locked versions, review of updates, scans, provenance | A changed lock file fails the build | 2 |
| Tampered release | Signed artifacts and provenance checked at update | An unsigned image is refused | 4 |
| Compromised agent key | Part 11 key rules (tiers, rate limits, revocation, audit) | A revoked key is rejected at once | 2 |
| Add-on compromise on the forum | The add-on can only return decisions. Meanders treats them as data and validates them | A malformed or impossible decision is rejected and logged | 2 |
| SQL injection | jOOQ and prepared statements, no string-built queries | Injection strings stored and read back as text | 2 |
| XSS, CSRF, CORS | Strict CSP, escaped output, CSRF tokens, a closed CORS list | Scripted payloads render as text | 2 |

### Fuzzing and parsers (gap 81)

Every parser of outside data (forum markup, HTML through Tika, Search Console
and GA4 responses, the status feed, the add-on's payloads, model metadata and
uploaded files) has a Jazzer fuzz target with a seed corpus. Short runs happen
in Tier 3, and full runs in Tier 4. A crash or a hang fails the gate.

### Supply chain (gaps 77 to 80)

* **Locked dependencies & supply-chain cool-off (Gap 192 / #96, Gap 237 /
  ADR-0097):** Gradle dependency locking and pnpm and Composer lock files are
  committed. A change to a lock file is reviewed like code. Composer runs with
  `--no-scripts`, pnpm replaces global `ignore-scripts=true` with a strict
  lockfile-verified `onlyBuiltDependencies` allowlist (`esbuild`, `lefthook`,
  `playwright`, `@dagger.io/dagger`) so required native build binaries install
  without enabling arbitrary postinstall scripts, and a Tier 2 CI check verifies
  Maven Central, npm, and Packagist artifact publication timestamps against
  `supply_chain.min_package_age_days` (default 7 days; emergency verified CVE
  overrides require an explicit owner note).
* **Model weight & OS container license gate (Gap 218 / #122):** Tier 4 verifies
  both container OS packages and Hugging Face model-card / tokenizer license
  metadata against GPL-3.0-or-later compatibility (`ADR-0019`, `ADR-0021`) by
  pinned license-manifest hash, blocking CC-BY-NC or incompatible weight cards.
* **Indirect prompt-injection barrier (Gap 182 / #86, ADR-0094):** MCP read
  tools returning raw untrusted forum text taint the calling agent session
  (`untrusted_text_read`), blocking direct state-changing `Tune` or remediation
  mutations unless issued from a clean session or accompanied by a hash-bound
  owner confirmation token from the Async Approval Inbox (part 11).
* **Encoding-aware repo privacy scanner & OAuth log scrubbing (Gaps 193–194 /
  #97–#98):** The Tier 1 privacy hook decodes Base64, URL-encoded (`%XX`),
  Punycode (`xn--`), and embedded SVG/text metadata before scanning against the
  local ADR-0019 blocklist. HTTP access logs and OpenTelemetry URL spans strip
  OAuth loopback `code=` and `state=` query parameters before emission.
* **Crawler SSRF protection on every redirect hop (Gap 191 / #95):** `crawl`
  pins DNS resolution per hop and rejects every RFC-1918, loopback, link-local,
  and IPv6 ULA target across all 3xx redirects.
* **Dashboard CSP & WebAuthn Passkey (Gap 190 / #94):** The dashboard enforces
  strict CSP (`script-src 'self'; object-src 'none'`, blocking `javascript:`
  URIs) against stored XSS from forum content and supports OS/hardware Passkey
  (WebAuthn) alongside TOTP.
* **First-boot enrollment token (Gap 201 / #105):** Initial owner password and
  TOTP enrollment require a one-time enrollment token printed only to the local
  Dell console log, completing only after one verified 6-digit TOTP code and
  recovery-code download confirmation.
* **SBOM.** CycloneDX SBOMs for every release artifact and image.
* **Provenance.** Signed build provenance following SLSA, with Sigstore, for
  every release (part 16).
* **Scanning.** OWASP Dependency-Check against a locally cached database in
  Tier 2, CodeQL and dependency review in Tier 3, full scans and licence
  compliance in Tier 4. Renovate proposes updates.
* **Licences.** Every dependency is checked against ADR-0021 and the project
  licence.
* **Images.** Pinned by digest, from official sources, scanned, with no tools
  that are not needed.

### Privacy (gaps 71 and 96)

* **Data held.** Forum public content, Search Console and GA4 aggregates, the
  owner's decisions, and the forum user ids of deciders. Meanders is built to
  avoid personal data. It does not store member profiles, private messages or
  restricted content. Personal-data detection (part 6) runs before storage.
* **Deletions.** When the sync finds a deleted post or page, Meanders removes the
  text, embeddings, entities and snippets derived from it, keeps aggregate
  numbers, and records the removal. Backups age out under their retention
  rules, and a restore re-applies the deletion log (a tombstone list) before
  the data is used. A tombstone is kept for as long as the oldest retained
  backup, and is never removed while any backup that could hold the deleted
  data exists.
* **Deletion requests.** A request about a person's data is handled by a tool
  that finds posts by the forum's user id, applies the same removal, and logs it.
* **Record of processing and impact assessment (gap 96).** The repository holds
  a record of processing: purposes, data categories, sources, retention,
  recipients (none), transfers (none) and security measures. A data protection
  impact assessment is written for the add-on's decision store and the
  personal-data detection. Both are updated when processing changes and are
  checked for staleness in Tier 4.
* **Telemetry stays on the home network** (gap 42). No data leaves for vendors.
  This part owns the rule, and part 14 describes the telemetry path that
  implements it.

### Repository privacy (ADR-0019)

A Tier 1 check scans every commit for the owner's real values (domains, hosting
providers, audience countries and languages, the topic list) using a list that
lives in the encrypted settings and is applied locally. The repository holds
only placeholders such as `{SITE_DOMAIN}` and `{FORUM_ROOT}`. The check's own
blocklist is never committed.

### Audit

Security-relevant events (logins, key creation, approvals, setting changes,
failed signatures, RLS denials) are audit events. They are append-only and have
alerts for unusual patterns.

### Backups and encryption (gap 27)

Backups are encrypted before leaving the Dell. The keys are separate from the
backup target. The restore drill proves that a backup can be decrypted with the
offline key copy (part 14).

## Alternatives considered

* **A secrets server.** Rejected: memory.
* **Opening a port with a reverse proxy for webhooks.** Rejected by ADR-0004.
* **Storing tokens in the Linux keyring only.** Good, but the database needs
  them after restores, so the encrypted copy lives in the schema.
* **No personal data at all.** Impossible: the add-on stores the decider's id.
  It is kept minimal.

## Cross-cutting concerns

* **Testing.** The negative tests above run in the tier named in the table: Tier 2, 3 or 4.
* **Observability.** Security events feed alerts without sensitive data.
* **Rollout.** Secrets handling, RLS and the leak checks ship in Release 1
  (`Stage B1`, before `Stage B2` data storage begins, ADR-0089, ADR-0091).

## Open questions

Open questions: none. Resolved by ADR-0029.
