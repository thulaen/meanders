# ADR-0024: Take selected ideas from the retired design pack

Status: Proposed (needs owner approval of the selection)
Date: 2026-12-02
Decided by: Owner asked for the selection. The agent made it, so the owner
approves it.

## Context

The owner had an earlier design pack for a different tool, written for
Python, Django, Angular, Airflow and Optuna. The owner is retiring it and asked
for every relevant idea, or missing detail of an idea, that Meanders doesn't already have to be specified
for Java and Spring Boot. Ideas that duplicate, overlap or conflict with
Meanders must be left out.

The retired pack stays private, because it names the owner's sites
(ADR-0019). This ADR and part 22 describe the ideas in new words, so nothing
in the repository identifies the owner.

## Decision

1. **Take 12 ideas.** [Part 22](../spec/22-operations-and-reliability.md)
   specifies them for Java 25 and Spring Boot, on top of the brief's stack
   (Temporal, Spring Modulith, Kafka, PostgreSQL, OpenSearch).
2. **Leave out the rest.** Part 22 lists each rejected idea with the rule it
   conflicts with or the Meanders feature it duplicates.
3. **Use ideas, not text.** Part 22 is written fresh for Meanders. It copies
   no wording from the retired pack.
4. **The retired pack is archived, not published.** The agent keeps a
   private archive outside the repository (and outside every cache) until the owner says to delete it.

## Alternatives considered

* Port the whole pack. Rejected: it duplicates the brief's job, outbox and
  dashboard design and conflicts with the stack and the trunk rules.
* Take nothing. Rejected: the pack holds useful reliability, incident,
  statistics and security ideas that the brief lacks.

## Consequences

* Part 22 adds work for parts 3, 4, 5, 8, 10, 12, 13 and 14. Each of those
  parts must absorb the matching section when it is written.
* The brief's text is unchanged. Part 22 adds to it and overrides nothing.
* The owner must approve the 12 selected ideas and the rejection list.
