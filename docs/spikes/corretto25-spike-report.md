# Spike 1 report: Amazon Corretto 25 preview and Gradle 9.x verification

Status: Passed on 2026-12-05 (Task `B0.5-09`, `REQ-33-001`, `REQ-33-002`)
Related: [part 33](../spec/33-build-order-and-maintenance.md),
[B0.5 plan](../build-plan/B0.5-pipeline-and-host.md),
[ADR-0022](../adr/0022-java-se-25-lts.md),
[ADR-0036](../adr/0036-amend-adr-0025-math-split-preview-and-ram-cap.md)

## Objective

Verify on the Dell host that the locked Amazon Corretto 25 LTS toolchain and
Gradle 9.x build and execute Java 25 `--enable-preview` and
`--add-modules jdk.incubator.vector` workloads offline from `/srv/data` with
zero caches or JVM temp files written to the OS SSD (`$HOME/.gradle` or `/tmp`).

## Execution command

```bash
bash tools/spikes/tests/test-corretto25-spike.sh
bash tools/spikes/tests/mutate-corretto25-spike.sh
bash tools/spikes/corretto25-spike.sh --format json
```

## Measured live results

| Check | Measured result | Status |
|---|---|---|
| Host environment | `Linux 7.0.0-44-generic amd64`, `/srv/data/meanders/tools/env.sh` sourced | PASS |
| Cache path containment | `MEANDERS_DATA_ROOT`, `GRADLE_USER_HOME`, `TMPDIR`, and `XDG_CACHE_HOME` resolve strictly under `/srv/data` | PASS |
| Java toolchain | `OpenJDK Runtime Environment Corretto-25.0.5.1.2 (build 25.0.5.1+2-LTS)` (`Amazon.com Inc.`, spec `25`, `JvmVendorSpec.AMAZON`) | PASS |
| JVM temp directory (`java.io.tmpdir`) | `/srv/data/meanders/tmp` (enforced via `GRADLE_OPTS` and `JavaExec` `-Djava.io.tmpdir`) | PASS |
| Gradle toolchain | `Gradle 9.9.3` (`--no-daemon --offline`, `auto-download=false`) | PASS |
| Vector API (`jdk.incubator.vector.DoubleVector`) | `Species[double, 4, S_256_BIT]`, `4` lanes, 17-element FMA dot product `-7.875`, scalar diff `0.0` (`<= 1e-9`) | PASS |
| `StructuredTaskScope` (JEP 505 preview) | `StructuredTaskScope.open(Joiner.allSuccessfulOrThrow())` forked virtual subtasks, joined sum `42` | PASS |
| Virtual Threads (`Thread.ofVirtual()`) | `Thread.currentThread().isVirtual() == true`, thread name `spike-vt` | PASS |
| OS SSD cache isolation (`$HOME/.gradle`) | `os_ssd_clean=true` (before/after `find -H` snapshot covering `gradle -v` and `runSpike` identical; `$TMPDIR` workspace removed on `EXIT`) | PASS |
| Live execution time | `4340 ms` (observed range `3812–4340 ms` across repeated cold `--no-daemon` runs) | PASS |

## Key technical findings

1. **Linux JVM `java.io.tmpdir` ignores `$TMPDIR`:** On Linux, HotSpot/Corretto
   defaults `java.io.tmpdir` to `/tmp` even when `TMPDIR=/srv/data/meanders/tmp`
   is exported. Stage `B1` Gradle builds and runtime services must explicitly
   pass `-Djava.io.tmpdir=${TMPDIR}` via `GRADLE_OPTS` and JVM `jvmArgs` so
   no JVM or Gradle temporary files spill onto the OS SSD.
2. **Corretto 25 system properties:** Amazon Corretto 25 reports
   `java.vendor=Amazon.com Inc.` and `java.vendor.version=Corretto-25.0.5.1.2`,
   while `java.runtime.name` is `OpenJDK Runtime Environment`. Runtime vendor
   assertions in Java code should check `java.vendor` and `java.vendor.version`
   alongside `java.specification.version == "25"` and
   `Runtime.version().feature() == 25`.
3. **Java 25 JEP 505 `StructuredTaskScope` API:** Java 25 uses static factory
   `StructuredTaskScope.open(Joiner.allSuccessfulOrThrow())` rather than the
   earlier JDK 21/24 constructor pattern. Both `compileJava` and `JavaExec`
   require `--enable-preview` (ADR-0036).
4. **Offline Gradle 9.9.3 toolchain resolution:** Setting
   `org.gradle.java.installations.auto-download=false`,
   `vendor = JvmVendorSpec.AMAZON`, and passing
   `--no-daemon --offline -g "$GRADLE_USER_HOME"` resolves Corretto 25 locally
   via `JavaLanguageVersion.of(25)` without network access and leaves
   `$HOME/.gradle` untouched.
5. **Vector API hardware width:** On the Dell CPU, `DoubleVector.SPECIES_PREFERRED`
   selects 256-bit SIMD (`4` double lanes) with exact zero FMA drift against
   scalar reference on a 17-element input exercising both vector and tail loops.

## Automated verification summary

* Script: `tools/spikes/corretto25-spike.sh` (`shellcheck` clean, zero Python)
* Unit and edge-case suite: `tools/spikes/tests/test-corretto25-spike.sh`
  (`72/72` PASS)
* Shell mutation suite: `tools/spikes/tests/mutate-corretto25-spike.sh`
  (`44/44` killed, `100%`, meeting `>= 90%` per ADR-0098)
