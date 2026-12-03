# ADR-0003: Interim ranking gate and agent-made labels

Status: Accepted (amended in part by ADR-0091 — ranking gates active in Release 1)
Date: 2026-12-01
Decided by: Owner (thulaen); the labeling safeguards below were proposed by an agent and were approved by the owner on 2026-12-02 (ADR-0029)

## Context

The nDCG@10 target of 0.95 needs a labeled evaluation set that does not exist (open question 3). The owner asked agents to judge and label on the owner's behalf.

## Decision

Until the labeled set reaches a minimum size (a setting), a candidate model must score no worse than the champion on nDCG@10 and Precision@6, and nDCG@10 and Precision@6 must each stay above a floor taken from the first measured baseline. Agents create the labels from Search Console, GA4 and add-on decisions. Safeguards: the labeling agent is a different model from the one being graded; labels never train the model they grade; a random audit sample goes to the owner, and the sample size is a setting; the owner's own accept and reject decisions always outrank agent labels.

## Alternatives considered

Champion comparison only (a weak first champion lets quality drift). An owner-labeled seed set (costs owner time, small sets give noisy scores).

## Consequences

The 0.95 target applies once the labeled set reaches its minimum size. The Precision@6 floor is also taken from the first measured baseline. Agent labels can be biased or circular, so the audit sample and the separation rule are mandatory. The specification must define the label schema and the audit workflow.
