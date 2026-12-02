# Owner decisions (confirmed)

Confirmed by the owner on 2026-12-02 ("approve all", ADR-0041). Every row below is decided. This file is history.

| Part | Setting or question | Proposed value | Reason |
|---|---|---|---|
| 01 | Release 1 shows the primary lift measure as "waiting for the window" and does not use it for acceptance | As written in the Success measure | Resolves the derived question on whether release 1 reports the measure |
| 02 | Experiment groups: a page sits in exactly one group of one experiment | As written in Relations | The part had no rule, and a page in both groups would break the lift estimate |
| 02 | Chunk target size | default 1,000 tokens (confirmed by the owner in ADR-0041) | The part gave only the 8,000-token maximum |
| 02 | Chunk minimum size | default 100 tokens (confirmed by the owner in ADR-0041) | Pieces below it merge into a neighbor, so no tiny chunks reach the index |
| 03 | Per-module database roles on one pool | `SET LOCAL ROLE` per transaction, no extra connections (confirmed by the owner in ADR-0041) | ADR-0029 accepts one role per module, and the pool cannot hold 24 pools inside 20 connections |
| 04 | Quiet hours for heavy jobs | default 01:00 to 06:00 in the site time zone (confirmed by the owner in ADR-0041) | ADR-0029 accepted "local night" without hours |
| 04 | Postgres connection budget of 20 | app 8, worker 4, temporal 4, aegis 2, backup and administration 2 (confirmed by the owner in ADR-0041) | The part gave the total but no split |
| 04 | Always-on memory above the admission ceiling | No heavy job admitted, dashboard reason, warning incident, limits lowered before release | The part left this case open |
| Appendix A | Lag window default for GA4 (setting per source) | 2 days, with 3 days for Search Console (confirmed by the owner in ADR-0041) | Part 5 and M1.9 state "1 to 2 days" without a default |
| 6 | `retrieval.late_interaction.min_gain` (gain that turns on technique 14) | 0.01 absolute nDCG@10 gain, with the lower bound of the paired bootstrap interval above zero | The brief says "only if evaluation shows a gain" and gives no size. |
| 6 | Meaning of "8k" for the late chunking window | 8,192 tokens, with chunks capped at 8,000 tokens | The part used both numbers without saying how they relate. |
| 7 | Weights when bounds and the sum of 1 conflict | Bounds win. Excess goes to methods with room. If all sit at a bound, record "weight sum below 1" and divide by the weight sum | Part 7 did not say which rule wins after clamping. |
| 8 | `ranking.retrain.min_new_labels` | 200 new labels | "When enough new labels arrive" had no number. |
| 8 | `ranking.eval.min_set_size` | 500 labeled pairs, or the size the 80 percent power check needs if larger | The 0.95 nDCG@10 target needs a starting size, and ADR-0029 says to set it from the baseline and power check. |
| 8 | `ranking.shadow.min_decisions` | 50 decisions | Shadow mode needs a minimum count besides the 7 days of M4.6. |
| 10 | `addon.poll.interval_minutes` | 5 | "Every few minutes" had no number. |
| 10 | `addon.request.max_body_kib` and `addon.request.max_per_minute` | 1,024 KiB and 60 requests per minute per endpoint | Size and rate limits had no defaults. |
| 10 | `addon.reject.note_max_chars` | 200 characters | The note for reason "other" had no length. |
| 10 | Health thresholds (`addon.health.*`) | Green: last poll at most 2 intervals old and no failed check or error in the last hour. Amber: more than 2 and at most 6 intervals, or a failed check or error in the last hour. Red: more than 6 intervals, a failed compatibility check or no cron run for 1 hour | Green, amber and red had no thresholds. |
| 15 | Identity that pushes the Tier 3 automatic revert commit | The Tier 3 pipeline's own service identity with a scoped token in the encrypted settings (ADR-0033); no agent pushes it | A revert must be a new commit (no history rewrite), and the part did not say who may push it to `main` |
| 16 | Where the owner's release approval is recorded | A dashboard approval bound to the commit and version, given once before the pipeline starts | The owner approves before the pipeline starts and no manual sign-off follows, so the pipeline needs a recorded approval to check |
| 16 | Files compared in the reproducible build check | Application jar, add-on archive and front-end bundle built twice must match by checksum; image digests are recorded but not compared | "Reproducible" had no check, and buildpack image output may not be byte-identical |
| 23 | Pass condition of the Dagger rootless-sandbox acceptance test (ADR-0033) | A pipeline run starts, builds a test image and exits inside the rootless sandbox with no host Docker socket mounted | ADR-0033 requires the test but states no pass condition, and part 23 needs one to list it as a test case |
| 22 | Recovery code set for the owner account (offline codes, accepted in ADR-0029): count, length and regeneration rule | Not set here. Part 13 holds the confirmed values (ADR-0041) | ADR-0029 accepted offline codes but no part gives their size, so no number is invented in part 22 |
| 18 | Java 25 install (Amazon Corretto 25, ADR-0022, ADR-0035) | Owner action: install now that the specification is approved | It was listed as a pending item. It is an action, not a decision, so it stays on the owner's list and no code can be built without it |
| 13 | Owner recovery code set (offline codes, ADR-0029): count, length, regeneration | 10 codes of 20 characters, stored hashed, regenerated as a full set on demand, warning when fewer than 3 remain (confirmed by the owner in ADR-0041) | ADR-0029 accepted offline codes but no part gave their size (see the part 22 row) |
| 4 | Prometheus retention setting | `metrics.retention_days` default 15 days and `metrics.retention_size_gb` default 2 GB on disk (confirmed by the owner in ADR-0041) | Part 4 said "short retention" and part 14 refers to a retention setting and a size limit without values |
| 23 | Start time of the Saturday night full run (ADR-0034) | 22:00 in the site time zone (confirmed by the owner in ADR-0041) | Part 23 and part 14 said "Saturday night" without a time |
| 16 / ADR-0035 | Order of owner approval and signing | Owner approval first (recorded before the pipeline starts), then the pipeline signs inside the release job | Clarifies ADR-0035 wording; no manual sign-off after the pipeline starts |
| 10 | Scope of WCAG 2.2 AA for the add-on | Add-on's own templates and controls only; pass condition is an automated check plus a keyboard run | The XenForo admin shell is not ours to change |
| 9 | Setting names for ported plugin rules | `ledger.throttle.*`, `ledger.publish.*`, `ledger.read.days`, `ledger.plan.late_approval_hours`, `ledger.dup.max_tries` | New names for plugin rules that had none |
| 9 | Forum searches per publication check | `ledger.publish.max_searches` default 8 (plugin autopilot cap) | Plugin value missing from the part |
| 8 | First-baseline case | Autotuner no-worse check only reports before the first baseline run; release gates stay hard | Power cannot be computed without a baseline |
