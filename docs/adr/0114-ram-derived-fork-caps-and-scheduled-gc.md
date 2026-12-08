# ADR-0114: RAM-derived fork caps and a scheduled seven-day GC

Status: Proposed
Date: 2026-12-08
Decided by: working agent (proposed; needs owner acceptance). Drafted
after a Dell host OOM killed a container on 2026-12-07.

## Context

In plain words: the machine had 16 PITest workers because it has 16
CPU threads, even though it only has 15 GB of RAM. Sixteen workers at
512 MB heap each is 8 GB, and with the desktop, a language server, and
leftover test containers the machine ran out of memory and the kernel
killed something.

The crash dump showed 19 Java processes holding 9.1 GB, 16 stale
Testcontainers reapers with 173 Postgres backends, and 12.7 GB of
anonymous memory on a 15 GB host with only a 2 GB compressed swap.

Two gaps caused it:

1. The worker count came from CPU count alone, with the host cap (16
   under 32 GiB, 72 on CodeBuild) as the only bound.
2. The seven-day prune in `meanders-ctl gc` (ADR-0011) was correct but
   nothing scheduled it, so abandoned labelled containers accumulated.

## Decision

1. `tools/host/memory-headroom.sh` derives a worker count from RAM:
   budget = 65 percent of RAM, minus a 3072 MB baseline for the OS,
   Docker, and Gradle, minus an optional `--stack-mb` reserve for the
   Compose stack. Each fork costs its heap plus 40 percent JVM
   overhead. The platform cap stays the ceiling, so CodeBuild is
   unchanged.
2. The result is written by `tools/host/setup-gradle-caps.sh` into a
   managed block in `GRADLE_USER_HOME/gradle.properties`, never into
   the repository, so a checked-in value cannot cripple CodeBuild and
   no annotated build file drags extra requirements into commits.
3. `tools/host/setup-gc-units.sh` installs a weekly systemd timer
   (Wednesday 03:00, persistent, jittered) that runs
   `meanders-ctl gc` with its seven-day default. Labelled Testcontainers
   containers and images are pruned after seven days; labelled volumes
   are pruned when unused; unlabelled volumes are never touched.

Host-only knobs (not Part 27 application settings, following the
`MEANDERS_DATA_ROOT` precedent): `MEANDERS_GRADLE_USER_HOME`,
`MEANDERS_STACK_RESERVE_MB`, `MEANDERS_MEMINFO_FILE` (tests only).

## Consequences

* On the Dell the caps become 9 PITest workers and 13 test forks
  instead of 16 and 16: about 5 GB less PITest fork heap and about
  1.6 GB less test-fork heap at the configured heaps.
* Mutation and test throughput drops slightly on this host; heavy
  suites already belong on CodeBuild (ADR-0107).
* The constants are starting values an operator can override by
  editing the managed block or passing flags; changing them for
  everyone needs a follow-up ADR.
