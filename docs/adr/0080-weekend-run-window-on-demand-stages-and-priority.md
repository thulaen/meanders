# ADR-0080: Weekend run window, on-demand stages and priority

Status: Accepted (amended in part by ADR-0097 and ADR-0100: weekday heavy test-stage, Stage S3a/S3b split, and global heavy-run failure/fault blocking)
Date: 2026-12-02
Decided by: Owner (thulaen), who answered four questions on 2026-12-02 after
asking whether heavy weekend tests finish on time and what happens when agents
need heavy tests. Drafted by an agent.

## Context

ADR-0079 stages the weekend suites within the test stage ceiling of part 34
but gave no time limit, no on-demand rule and no collision rule.

## Decision

1. **Window.** The weekend full run starts at the time part 23 owns and may
   run until the end of Sunday in the site time zone (`weekend.window_end`,
   default Sunday 23:59, owned by part 23). The report is written when the
   run ends or at the window end. A stage not finished at the window end is
   flagged overdue, and the next weekend run or an on-demand start runs it.
2. **On demand.** An agent may start one heavy stage at any time during the
   week. On a weekday the stage runs in the day state, so it must fit
   the day job ceiling (`resources.day_job_ceiling_gb`). A stage above that
   ceiling waits for the weekend run. No weeknight test-stage state exists.
3. **Priority.** Agent work wins. When an agent starts a build or test during a
   weekend stage, the stage stops at its checkpoint and tears its containers
   down, which frees its memory (a paused container keeps its memory, so
   pausing is not used). The agent job then runs in the weekend state of part
   34, and the stage restarts from its checkpoint when the agent job ends.
4. **Resume.** An interrupted stage restarts from its last checkpoint, not from
   its beginning. Finished stages keep their results.

## Alternatives considered

* A hard Sunday 06:00 deadline: a slow first run would fail on time alone.
* No deadline: could collide with Monday work.
* Heavy run keeps the machine: delays agent work by a whole stage.
* Restart the whole run: wastes a night on a late failure.

## Consequences

* A heavy stage never blocks an agent, but the weekend run can take longer, and
  repeated interruptions can push stages past Sunday. The report shows the time stages were stopped.
* Part 23 and the traceability cite this ADR. Numbers stay in part 34.
