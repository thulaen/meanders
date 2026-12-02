# Rules for closing traceability findings

Status: Working note for the closing pass (ADR-0031). Deleted when the pass ends.

1. Each part's `## Findings` list in `docs/traceability/<part>.md` is the work
   list. Fix the part in `docs/spec/`, update the affected rows, then delete the
   closed finding. A finding that cannot be fixed without an owner decision
   stays, and is copied to `docs/traceability/OWNER-DECISIONS.md` (see below).
2. **Open questions sections.** ADR-0029 accepted every recommendation. Replace
   each part's "Open questions" section with "Open questions: none. Resolved by
   ADR-0029" and move each question's accepted recommendation into the design
   text as a statement, if the design text does not already say it. Keep
   `docs/spec/18-open-questions.md` rows as history.
3. **Conflicts.** The newer accepted ADR wins over older text. ADR-0032 (100
   percent everywhere) beats any lower threshold. ADR-0034 (13 GB), ADR-0035
   (Corretto 25, key signing by the pipeline) and ADR-0036 to ADR-0040 apply.
   Where two parts disagree and no ADR decides, choose the reading that matches
   the brief (`docs/handoff-brief.md`) and write it in both parts.
4. **Missing defaults.** Do not invent a number silently. Write the proposed
   value in the part as `default X (proposed, owner to confirm)` and add one line
   to `docs/traceability/OWNER-DECISIONS.md`: part, setting, proposed value,
   reason. The owner confirms them in one batch.
5. Typos, garbled sentences, stale cross-references and wrong gap lists are
   fixed outright.
6. Edit only the parts and traceability files assigned to you. A conflict with a
   part you do not own goes into `docs/traceability/CROSS-PART.md` (part, other
   part, what conflicts, suggested fix).
7. Style: US English, sentence-case headings, no em dashes, no real domains,
   hosts or IPs (use placeholders), no Python. Do not touch hooks, skills or
   `.claude/`. Do not commit.
