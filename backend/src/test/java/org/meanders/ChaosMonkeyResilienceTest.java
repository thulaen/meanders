// REQ: REQ-15-010
// REQ: REQ-15-122
// REQ: REQ-15-123
// REQ: REQ-15-124
// REQ: REQ-29-021
// REQ: REQ-29-023
// REQ: REQ-33-007
package org.meanders;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import de.codecentric.spring.boot.chaos.monkey.configuration.*;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.parallel.Execution;
import org.junit.jupiter.api.parallel.ExecutionMode;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;
import org.springframework.boot.autoconfigure.AutoConfigurations;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.EnableAspectJAutoProxy;
import org.springframework.core.env.Profiles;
import org.springframework.stereotype.Service;

/** Chaos Monkey Spring Boot 4.0.0 fault/latency injection tests (ADR-0104). */
@Tag("chaos")
@Execution(ExecutionMode.SAME_THREAD)
class ChaosMonkeyResilienceTest {

    private final ApplicationContextRunner runner =
            new ApplicationContextRunner()
                    .withConfiguration(
                            AutoConfigurations.of(
                                    ChaosMonkeyConfiguration.class))
                    .withUserConfiguration(ChaosTestConfig.class)
                    .withPropertyValues(
                            "chaos.monkey.enabled=true",
                            "chaos.monkey.watcher.service=true",
                            "chaos.monkey.assaults.level=1",
                            "chaos.monkey.assaults.deterministic=true");

    @Test
    void chaosMonkeyProfileIsActiveDuringChaosTestTask() {
        runner.run(ctx -> {
            assertThat(ctx).hasNotFailed();
            assertThat(ctx.getEnvironment()
                    .acceptsProfiles(Profiles.of("chaos-monkey")))
                    .isTrue();
        });
    }

    @Test
    void chaosMonkeyInjectsExceptionAssaultAndFailsClosedSafely() {
        runner.withPropertyValues(
                        "chaos.monkey.assaults.exceptions-active=true",
                        "chaos.monkey.assaults.latency-active=false")
                .run(ctx -> {
                    ChaosProbeService svc = ctx.getBean(
                            ChaosProbeService.class);
                    FailClosedCaller caller = ctx.getBean(
                            FailClosedCaller.class);
                    assertThatThrownBy(svc::executeOperation)
                            .isInstanceOf(RuntimeException.class);
                    Result<String> safe = caller.callSafely();
                    assertThat(safe.isErr()).isTrue();
                    assertThat(safe.errorOption())
                            .isPresent()
                            .get()
                            .isInstanceOf(DomainError.Transient.class);
                });
    }

    @Test
    void chaosMonkeyInjectsDeterministicLatencyOnWatchedService() {
        runner.withPropertyValues(
                        "chaos.monkey.assaults.exceptions-active=false",
                        "chaos.monkey.assaults.latency-active=true",
                        "chaos.monkey.assaults.latency-range-start=25",
                        "chaos.monkey.assaults.latency-range-end=25")
                .run(ctx -> {
                    FailClosedCaller caller = ctx.getBean(
                            FailClosedCaller.class);
                    long startNs = System.nanoTime();
                    Result<String> result = caller.callSafely();
                    long elapsedMs = (System.nanoTime() - startNs) / 1_000_000L;
                    assertThat(result).isEqualTo(Result.ok("ok-1"));
                    assertThat(elapsedMs).isGreaterThanOrEqualTo(20L);
                });
    }

    @TestConfiguration(proxyBeanMethods = false)
    @EnableAspectJAutoProxy
    static class ChaosTestConfig {

        @Bean
        ChaosProbeService chaosProbeService() {
            return new ChaosProbeService();
        }

        @Bean
        FailClosedCaller failClosedCaller(ChaosProbeService probe) {
            return new FailClosedCaller(probe);
        }
    }

    @Service
    static class ChaosProbeService {
        private final AtomicInteger calls = new AtomicInteger();

        public String executeOperation() {
            return "ok-" + calls.incrementAndGet();
        }
    }

    static class FailClosedCaller {
        private final ChaosProbeService probe;

        FailClosedCaller(ChaosProbeService probe) {
            this.probe = probe;
        }

        Result<String> callSafely() {
            try {
                return Result.ok(probe.executeOperation());
            } catch (RuntimeException ex) {
                return Result.err(new DomainError.Transient(
                        ErrorCode.of("chaos.injected.failure"),
                        "Chaos assault handled fail-closed"));
            }
        }
    }
}
