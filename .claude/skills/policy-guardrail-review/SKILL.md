---
name: policy-guardrail-review
description: Use when a staged change touches OPA policies, method weights, meta-algorithm layers M1-M5, or feature flags to enforce ADR-0017 and ADR-0020.
---

# Policy and guardrail review

Run this review whenever the staged change touches Open Policy Agent (OPA)
rules, method weights, meta-algorithms (M1–M5), or OpenFeature flags. Read
the whole staged diff first (`git diff --cached`). Don't edit files during a
review. Report findings only.

## Checklist

* Every scoring method has `0 < floor < start < ceiling <= share cap`, and
  no agent or meta-algorithm can set a weight to zero or switch a method off
  (only the owner may disable a method for safety via M1.10, ADR-0017).
* Rule/check methods have `Weight: none (rule)` and settings can only match
  or tighten owner rules, never loosen them.
* Feature flags (OpenFeature, ADR-0028) only hide unbuilt methods and are
  removed once built.
* Meta-algorithm authority hierarchy (M1 > M2 > M3/M4, M5 timing only) and
  cooldowns are respected; M1 never waits on M5; no core-update freezes on
  placement or tuning (ADR-0020).
* OPA policy vetoes (M1.7) cannot be bypassed by any agent or MCP call.

## What blocks

Any zero weight floor, agent-accessible method kill switch, loosened owner
rule, or bypassed OPA policy is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW policy-guardrail-review: PASS` when there are no blocking findings, or
`REVIEW policy-guardrail-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
