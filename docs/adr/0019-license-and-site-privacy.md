# ADR-0019: License under the GPL and keep the owner's sites out of the repository

Status: Accepted (licence resolved: GPL-3.0-or-later, confirmed by the owner on 2026-12-02)
Date: 2026-12-02
Decided by: Owner (thulaen)

## Context

ADR-0018 allows the Smile library, which an agent reads as GPLv3 (not yet
verified from its licence file). The Meanders repository is public and has no
licence file. The owner also does not want the repository to identify the
owner's websites.

## Decision

1. **Licence.** License Meanders under the GPL and keep the repository
   public. The version is open (part 21, open question 11).
2. **Privacy rule.** Nothing in the repository may name or identify the
   owner's websites. That covers domain names and subdomains, other owned
   domains, hosting providers, the audience's countries, the audience's
   languages, the forum's topic list and the ledger's links. Documents use
   placeholders such as `{SITE_DOMAIN}` and `{FORUM_ROOT}`. The real values
   live in encrypted settings outside the repository.
3. **Current files.** An agent replaced every such mention in the current
   files with placeholders. Plugin reference files keep their logic and
   gain placeholders instead of real values.
4. **History.** The owner chose to rewrite history in place, so no commit
   contains the names. This conflicts with the no-force-push rule, so agents
   don't run it. A script outside the repository does the rewrite, and the
   owner runs it (see Consequences).
5. **Agents.** Every agent follows the privacy rule. The rule is in
   `AGENTS.md`, and part 17 repeats it.
6. **Amends ADR-0018.** Competitor tracking is removed and discarded, and
   ADR-0018's licence question is resolved by decision 1 above.

## Alternatives considered

* Keeping the repository private (GPL obligations arise on distribution). The
  owner chose public with the GPL.
* A new repository with one clean commit. The owner chose to rewrite history
  in place.
* Keeping Smile out of the build. The owner chose to use Smile.

## Consequences

* **Placeholders.** The plugin files are no longer byte-for-byte copies. The
  only changes are placeholder tokens, and `reference/plugin/README.md`
  lists them.
* **Test data.** The anonymized forum copy for the test installation must
  also remove the site's name and URLs.
* **History rewrite.** The rewrite changes every commit identifier and needs
  a force-push. Commit messages and trailers stay. GitHub may keep cached
  views of the old commits until GitHub support removes them, and anyone who
  already cloned the repository keeps the old history. The old text can't be
  recalled from clones or caches.
* **Enforcement.** A tier 1 check could block commits that contain a name
  from a deny-list kept outside the repository. Changing the hooks needs the
  owner's approval (part 17).
* **Licence file.** A `LICENSE` file is added when the owner confirms the
  version.
