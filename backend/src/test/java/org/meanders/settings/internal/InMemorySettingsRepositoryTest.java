// REQ: REQ-26-007
package org.meanders.settings.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.meanders.settings.api.EntityTag;
import org.meanders.settings.api.SettingValue.IntVal;
import org.meanders.settings.api.SettingsRepository.CasResult;
import org.meanders.settings.api.SettingsSnapshot;
import org.meanders.settings.api.VersionConflict.SettingDiff;

/** Tests for InMemorySettingsRepository (REQ-26-007, Test case 8). */
class InMemorySettingsRepositoryTest {

    private static final SiteId SITE = new SiteId(
            UUID.fromString("11111111-1111-4111-8111-111111111111"));

    private static InMemorySettingsRepository newRepo(
            AtomicReference<Instant> clockRef) {
        var reg = new DefaultSettingRegistry();
        var val = new DefaultSettingsValidator(reg);
        Clock clock = new Clock() {
            @Override public ZoneOffset getZone() { return ZoneOffset.UTC; }

            @Override public Clock withZone(ZoneId zone) { return this; }

            @Override public Instant instant() { return clockRef.get(); }
        };
        return new InMemorySettingsRepository(reg, val, clock);
    }

    @Test
    void initializesAndUpdatesWithVersionAndIfMatchHeaders() {
        var now = new AtomicReference<>(Instant.parse("2026-12-06T12:00:00Z"));
        var repo = newRepo(now);
        assertThat(repo.find(SITE)).isEmpty();

        SettingsSnapshot s1 = repo.loadOrInitialize(SITE);
        assertThat(s1.version()).isEqualTo(1L);
        assertThat(s1.etag()).isEqualTo(EntityTag.strong(1L));
        assertThat(repo.find(SITE)).contains(s1);
        assertThat(repo.loadOrInitialize(SITE)).isEqualTo(s1);

        now.set(Instant.parse("2026-12-06T12:01:00Z"));
        CasResult r2 = repo.compareAndSet(
                SITE, 1L, Map.of("pagination.default_size", new IntVal(50)));
        assertThat(r2).isInstanceOf(CasResult.Applied.class);
        SettingsSnapshot s2 = ((CasResult.Applied) r2).snapshot();
        assertThat(s2.version()).isEqualTo(2L);
        assertThat(s2.updatedAt())
                .isEqualTo(Instant.parse("2026-12-06T12:01:00Z"));
        assertThat(s2.settings().intValue("pagination.default_size"))
                .isEqualTo(50);

        CasResult bad = repo.compareAndSet(
                SITE, 2L, Map.of("pagination.default_size", new IntVal(999)));
        assertThat(bad).isInstanceOf(CasResult.Invalid.class);
        assertThat(repo.find(SITE)).contains(s2);

        assertApplied(repo.compareAndSetIfMatch(
                SITE, "\"v2\"",
                Map.of("pagination.default_size", new IntVal(60))), 3L);
        assertApplied(repo.compareAndSetIfMatch(
                SITE, "*",
                Map.of("pagination.default_size", new IntVal(40))), 4L);
    }

    @Test
    void rejectsMalformedAndWeakIfMatchHeaders() {
        var now = new AtomicReference<>(Instant.parse("2026-12-06T12:00:00Z"));
        var repo = newRepo(now);
        repo.loadOrInitialize(SITE);

        CasResult malformed = repo.compareAndSetIfMatch(
                SITE, "not-an-etag",
                Map.of("pagination.default_size", new IntVal(30)));
        assertThat(malformed).isInstanceOf(CasResult.Invalid.class);
        assertThat(((CasResult.Invalid) malformed).error().eventCode().value())
                .isEqualTo("SETTINGS.INVALID_IF_MATCH");

        assertApplied(repo.compareAndSet(
                SITE, 1L, Map.of("pagination.default_size", new IntVal(45))),
                2L);
        CasResult negVer = repo.compareAndSet(
                SITE, -1L, Map.of("pagination.default_size", new IntVal(30)));
        assertThat(negVer).isInstanceOf(CasResult.Invalid.class);
        assertThat(((CasResult.Invalid) negVer).error().eventCode().value())
                .isEqualTo("SETTINGS.INVALID_VERSION");
        CasResult weak = repo.compareAndSetIfMatch(
                SITE, "W/\"v2\"",
                Map.of("pagination.default_size", new IntVal(55)));
        assertThat(weak).isInstanceOf(CasResult.Conflict.class);
        var weakConflict = ((CasResult.Conflict) weak).conflict();
        assertThat(weakConflict.expectedVersion()).isEqualTo(2L);
        assertThat(weakConflict.actualVersion()).isEqualTo(2L);
        assertThat(weakConflict.diffs().getFirst().changedSinceExpected())
                .isFalse();
    }

    @Test
    void buildsConflictDiffAndEvictsBoundedHistory() {
        var now = new AtomicReference<>(Instant.parse("2026-12-06T12:00:00Z"));
        var repo = newRepo(now);
        assertApplied(repo.compareAndSet(
                SITE, 1L, Map.of("pagination.default_size", new IntVal(45))),
                2L);

        CasResult stale = repo.compareAndSet(
                SITE, 1L, Map.of("pagination.max_size", new IntVal(150)));
        var conflict = ((CasResult.Conflict) stale).conflict();
        assertThat(conflict.diffs()).extracting(SettingDiff::key)
                .containsExactly("pagination.default_size",
                        "pagination.max_size");
        assertThat(conflict.diffs().getFirst().changedSinceExpected()).isTrue();
        assertThat(conflict.diffs().get(1).changedSinceExpected()).isFalse();

        long ver = 2L;
        int totalUpdates = InMemorySettingsRepository.MAX_HISTORY_PER_SITE + 2;
        for (int i = 0; i < totalUpdates; i++) {
            assertApplied(repo.compareAndSet(
                    SITE, ver++, Map.of("pagination.default_size",
                            new IntVal(20 + (i % 50)))), ver);
        }
        CasResult evicted = repo.compareAndSet(
                SITE, 1L, Map.of("pagination.default_size", new IntVal(35)));
        assertThat(((CasResult.Conflict) evicted).conflict().diffs().getFirst()
                .changedSinceExpected()).isFalse();
    }

    @Test
    void concurrentCompareAndSetAllowsOneWinnerAndReturnsVersionConflict()
            throws InterruptedException, ExecutionException {
        var now = new AtomicReference<>(Instant.parse("2026-12-06T12:00:00Z"));
        var repo = newRepo(now);
        repo.loadOrInitialize(SITE);

        var ready = new CountDownLatch(2);
        var start = new CountDownLatch(1);
        try (var pool = Executors.newFixedThreadPool(2)) {
            var taskA = raceTask(repo, ready, start, 55);
            var taskB = raceTask(repo, ready, start, 65);
            Future<CasResult> fA = pool.submit(taskA);
            Future<CasResult> fB = pool.submit(taskB);
            assertThat(ready.await(5, TimeUnit.SECONDS)).isTrue();
            start.countDown();

            List<CasResult.Applied> applied = new ArrayList<>();
            List<CasResult.Conflict> conflicts = new ArrayList<>();
            for (CasResult res : List.of(fA.get(), fB.get())) {
                if (res instanceof CasResult.Applied a) {
                    applied.add(a);
                } else if (res instanceof CasResult.Conflict c) {
                    conflicts.add(c);
                }
            }
            assertThat(applied).hasSize(1);
            assertThat(conflicts).hasSize(1);
            var conflict = conflicts.getFirst().conflict();
            assertThat(conflict.expectedVersion()).isEqualTo(1L);
            assertThat(conflict.actualVersion()).isEqualTo(2L);
            assertThat(conflict.diffs().getFirst().changedSinceExpected())
                    .isTrue();
        }
    }

    private static Callable<CasResult> raceTask(
            InMemorySettingsRepository repo, CountDownLatch ready,
            CountDownLatch start, int value) {
        return () -> {
            ready.countDown();
            if (!start.await(5, TimeUnit.SECONDS)) {
                throw new IllegalStateException("latch timeout");
            }
            return repo.compareAndSet(
                    SITE, 1L, Map.of("pagination.default_size",
                            new IntVal(value)));
        };
    }

    private static void assertApplied(CasResult res, long expectedVersion) {
        assertThat(res).isInstanceOf(CasResult.Applied.class);
        assertThat(((CasResult.Applied) res).snapshot().version())
                .isEqualTo(expectedVersion);
    }
}
