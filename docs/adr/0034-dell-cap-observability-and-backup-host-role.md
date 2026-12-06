# ADR-0034: Dell memory cap, observability stack and the role of the second machine

Status: Accepted (reduced product mode of part 23 superseded in part by ADR-0079; the always-on total of item 6 is now owned by part 34; LGTM observability amended by ADR-0093; item 5 amended in part by ADR-0101 for initial local Dell-only backup mode)
Date: 2026-12-02
Decided by: Owner (thulaen). The numbers were drafted by an agent and are
verified by the memory tests of part 15.

## Context

The brief set a 12 GB memory cap for everything Meanders runs on the Dell. The
owner wants Aegis, Grafana-based observability and all heavy test jobs on the
Dell. A second Linux machine (`{BACKUP_HOST}`, a small always-on box) is too small for
those jobs.

## Decision

1. **Cap raised to 13 GB.** The Dell has 16 GB. The parent cgroup limit is 13 GB.
   This supersedes the 12 GB cap in the brief and in ADR-0023.
2. **Observability.** OpenTelemetry with Grafana, Prometheus and an OpenTelemetry
   collector on the Dell. Logs and traces use the existing OpenSearch (brief).
   GlitchTip is not used (it is a Python application).
3. **SonarQube is not used.** SpotBugs with FindSecBugs, PMD and CodeQL replace
   it. Their findings go to Aegis.
4. **Heavy tests on the Dell.** Unit, coverage, SpotBugs, and the weekend full
   run all run on the Dell. The scheduler keeps them from starving the app
   (part 4). The weekend full run starts on Saturday night.
5. **Role of `{BACKUP_HOST}`.** It holds backups, the cold tier of history (Parquet), and
   a git mirror. It runs no checks. No network-attached storage is named: `{BACKUP_HOST}`
   is the backup target of ADR-0013.
6. **Memory limits.** Part 4 gives the new table, with the always-on total at
   12.75 GB under a 13 GB cap.

## Alternatives considered

* Keeping a 12 GB cap and trimming: rejected by the owner.
* Heavy jobs on `{BACKUP_HOST}`: too little memory and CPU.
* Sentry or GlitchTip: Python.

## Consequences

* The host keeps 3 GB for the operating system and the file cache.
* The weekend run uses a reduced product mode and staged suites (part 23).
* Part 14 adds host care for disk wear, time sync, patches and certificates.
