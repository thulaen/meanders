---
name: supply-chain-license-review
description: Use when a staged change adds or updates dependencies, build files, or release configs to verify locking, SBOMs, CVEs, and GPL-3.0-or-later compatibility.
---

# Supply-chain and licence review

Run this review whenever the staged change touches Gradle version catalogs,
`package.json`/`pnpm-lock.yaml`, `composer.json`/`composer.lock`, or release
signing configs. Read the whole staged diff first (`git diff --cached`).
Don't edit files during a review. Report findings only.

## Checklist

* Every runtime dependency is compatible with Meanders' GPL-3.0-or-later
  licence (ADR-0019, ADR-0021); test-only dependencies with incompatible
  licences (such as EPL-2.0 `jqwik`, ADR-0025) are never linked into
  distributed runtime artifacts.
* Dependencies are pinned and locked (Gradle dependency locking, `pnpm`
  lockfile, `composer.lock`) with no floating versions.
* CycloneDX SBOM generation, SLSA provenance (Sigstore), and artifact
  signing (JReleaser, ADR-0035) remain intact.
* No known critical/high CVEs introduced (`OWASP Dependency-Check`,
  `pnpm audit`, `composer audit`, Roave Security Advisories).
* No Python packages or vendored/generated code edited by hand.

## What blocks

Any GPL-3.0-or-later licence conflict in runtime code, unlocked dependency,
or broken SBOM/signing step is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW supply-chain-license-review: PASS` when there are no blocking findings, or
`REVIEW supply-chain-license-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
