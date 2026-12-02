# Security and privacy

Status: Approved by the owner on 2026-12-02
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
* **Leak checks.** A test seeds a canary secret and asserts that it appears in
  no log, trace, diagnostic bundle, error response or front-end bundle.

### Network and transport (gap 53)

* TLS on the application port with a certificate from a private authority, or
  from the owner's choice, valid for the Dell's name. Browsers get the
  authority's root through the owner's own device setup.
* Mutual TLS for workers on other machines, with certificates issued by the
  primary host and short lifetimes.
* Outbound calls to the forum use HTTPS with normal validation and a host-name
  check.
* A host firewall allows only the application port from the home network, SSH
  from the owner's devices, and nothing else inbound.

### Authentication and sessions

* A single owner account for the dashboard with a strong password and
  multi-factor authentication. Sessions are short and renewable.
* Password and multi-factor recovery use time-limited single-use reset links,
  answers that do not reveal whether an account exists, rate limits and audit. A
  reset never removes multi-factor authentication. A recovery path works when
  the main application is down, and it never grants unauthenticated
  administration. Because there is one owner, the recovery path is a command on
  the Dell that needs SSH access and the age key.
* Agent keys are covered in part 11.

### Authorization and row-level security

* Every table has row-level security (gap list: RLS) by `site_id`, and no
  application role is a superuser or bypasses RLS.
* One database role per module and schema (part 3). Cross-schema access is
  denied.
* The application sets the scope with `SET LOCAL` at the start of each
  transaction from the `ScopedValue`. A missing scope fails closed, including
  on pooled connections. Tier 2 tests check this on every table.

### Threat model per module (gap 76)

Each module has a threat table in its own spec section. The shared threats and
controls are below, extended from part 22 item 12.

| Threat | Control | Negative test |
|---|---|---|
| Forum or web text carries instructions | Text is data. Crawled text is never passed to a tool as an instruction. MCP mutation tools stay behind tiers and owner approval | Planted instruction text changes nothing |
| SSRF through the crawler or a submitted URL | Fixed origin allowlist, no private or loopback addresses, safe redirect handling, Tika resource limits | Loopback, private range and redirect injection are rejected |
| Replay or spoof of a suggestion | Signing, body limit, nonce, timestamp window, re-read of committed state (part 10) | Duplicate and spoofed requests change nothing |
| RLS bypass | Non-owner roles, no superuser, scope bound per transaction | Missing scope fails closed |
| Stale worker overwrite | Fencing tokens (part 22 item 2) | A late worker cannot replace a newer result |
| Diagnostic leak | Allowlist redaction | A seeded secret is absent from logs and bundles |
| Resource exhaustion | Bounded sizes, fair queues, deadlines | A huge input and a retry storm stay bounded |
| Container escape through the CI runner | The runner never mounts the host Docker socket | The runner has no socket |
| Malicious model file | Checksums, size limits, models run in a container with no network | A model with a bad checksum is refused |
| Malicious dependency | Locked versions, review of updates, scans, provenance | A changed lock file fails the build |
| Tampered release | Signed artifacts and provenance checked at update | An unsigned image is refused |
| Compromised agent key | Tiers, rate limits, revocation, audit | A revoked key is rejected at once |
| Add-on compromise on the forum | The add-on can only return decisions. Meanders treats them as data and validates them | A malformed or impossible decision is rejected and logged |
| SQL injection | jOOQ and prepared statements, no string-built queries | Injection strings stored and read back as text |
| XSS, CSRF, CORS | Strict CSP, escaped output, CSRF tokens, a closed CORS list | Scripted payloads render as text |

### Fuzzing and parsers (gap 81)

Every parser of outside data (forum markup, HTML through Tika, Search Console
and GA4 responses, the status feed, the add-on's payloads, model metadata and
uploaded files) has a Jazzer fuzz target with a seed corpus. Short runs happen
in Tier 3, and full runs in Tier 4. A crash or a hang fails the gate.

### Supply chain (gaps 77 to 80)

* **Locked dependencies.** Gradle dependency locking and pnpm and Composer lock
  files are committed. A change to a lock file is reviewed like code.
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
  the data is used.
* **Deletion requests.** A request about a person's data is handled by a tool
  that finds posts by the forum's user id, applies the same removal, and logs it.
* **Record of processing and impact assessment (gap 96).** The repository holds
  a record of processing: purposes, data categories, sources, retention,
  recipients (none), transfers (none) and security measures. A data protection
  impact assessment is written for the add-on's decision store and the
  personal-data detection. Both are updated when processing changes and are
  checked for staleness in Tier 4.
* **Telemetry stays on the home network** (gap 42). No data leaves for vendors.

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

* **Testing.** The negative tests above run in Tier 2 and Tier 3.
* **Observability.** Security events feed alerts without sensitive data.
* **Rollout.** Secrets handling, RLS and the leak checks come in phase 1,
  before any data is stored.

## Open questions

1. **Certificate authority.** A private authority or a public certificate for a
   name you control? Recommendation: private, so no name is published.
2. **Multi-factor method.** Authenticator app codes or a hardware key?
   Recommendation: authenticator codes now, a hardware key as an option.
3. **Deletion log retention.** How long keep tombstones? Recommendation: as long
   as the oldest backup.
