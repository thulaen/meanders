// REQ: REQ-25-013
package org.meanders;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.RunId;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;

/** Verifies root Clock and seeded RNG beans (Part 25, REQ-25-013). */
class RootConfigTest {

    private final ApplicationContextRunner runner =
            new ApplicationContextRunner()
                    .withUserConfiguration(RuntimeDeterminismConfig.class);

    @Test
    void rootConfigProvidesUtcClockAndSeededRandomFactory() {
        runner.run(ctx -> {
            assertThat(ctx).hasSingleBean(Clock.class);
            assertThat(ctx).hasSingleBean(SeededRandomFactory.class);
            Clock clock = ctx.getBean(Clock.class);
            assertThat(clock.getZone()).isEqualTo(ZoneOffset.UTC);

            SeededRandomFactory rngFactory =
                    ctx.getBean(SeededRandomFactory.class);
            RunId runA = new RunId(
                    UUID.fromString("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"));
            RunId runB = new RunId(
                    UUID.fromString("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"));
            var genA1 = rngFactory.forRun(runA);
            var genA2 = rngFactory.forRun(runA);
            var genB = rngFactory.forRun(runB);

            long first = genA1.nextLong();
            assertThat(genA2.nextLong()).isEqualTo(first);
            assertThat(genA1.split().nextLong())
                    .isEqualTo(genA2.split().nextLong());
            assertThat(genB.nextLong()).isNotEqualTo(first);
            assertThat(rngFactory.forSeed(42L).nextLong())
                    .isEqualTo(rngFactory.forSeed(42L).nextLong());
        });
    }

    @Test
    void testsCanOverrideDefaultClockWithFixedClock() {
        Instant fixed = Instant.parse("2026-12-06T00:00:00Z");
        runner.withBean(Clock.class, () -> Clock.fixed(fixed, ZoneOffset.UTC))
                .run(ctx -> {
                    assertThat(ctx).hasSingleBean(Clock.class);
                    assertThat(ctx.getBean(Clock.class).instant())
                            .isEqualTo(fixed);
                });
    }
}
