// REQ: REQ-25-006
// REQ: REQ-28-001
package org.meanders.kernel.error;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.Function;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import org.jspecify.annotations.NullUnmarked;
import org.junit.jupiter.api.Test;

/** Unit and jqwik property tests for sealed Result monad and laws. */
class ResultTest {

    private static final DomainError ERR_A = new DomainError.Transient(
            ErrorCode.of("NET_TIMEOUT"), "upstream timed out");
    private static final DomainError ERR_B = new DomainError.PolicyDenied(
            ErrorCode.of("OPA_DENIED"), "mutation denied");

    @Test
    void okAndErrExposeExpectedFlagsOptionsAndPatternMatch() {
        Result<String> ok = Result.ok("hello");
        Result<String> err = Result.err(ERR_A);

        assertThat(ok.isOk()).isTrue();
        assertThat(ok.isErr()).isFalse();
        assertThat(ok.valueOption()).contains("hello");
        assertThat(ok.errorOption()).isEmpty();

        assertThat(err.isOk()).isFalse();
        assertThat(err.isErr()).isTrue();
        assertThat(err.valueOption()).isEmpty();
        assertThat(err.errorOption()).contains(ERR_A);

        assertThat(render(ok)).isEqualTo("OK:hello");
        assertThat(render(err)).isEqualTo("ERR:NET_TIMEOUT");
    }

    @Test
    void combinatorsTransformAndShortCircuitCleanly() {
        AtomicBoolean invoked = new AtomicBoolean(false);
        Result<Integer> ok = Result.ok(7);
        Result<Integer> err = Result.err(ERR_A);

        assertThat(ok.map(n -> n * 2)).isEqualTo(Result.ok(14));
        assertThat(err.map(n -> { invoked.set(true); return n * 2; }))
                .isEqualTo(Result.err(ERR_A));

        assertThat(ok.flatMap(n -> Result.ok("n=" + n)))
                .isEqualTo(Result.ok("n=7"));
        assertThat(ok.flatMap(n -> Result.err(ERR_B)))
                .isEqualTo(Result.err(ERR_B));
        assertThat(err.flatMap(n -> {
            invoked.set(true);
            return Result.ok(1);
        })).isEqualTo(Result.err(ERR_A));

        assertThat(ok.mapError(e -> { invoked.set(true); return ERR_B; }))
                .isSameAs(ok);
        assertThat(err.mapError(e -> ERR_B)).isEqualTo(Result.err(ERR_B));

        assertThat(ok.recover(e -> { invoked.set(true); return 0; }))
                .isSameAs(ok);
        assertThat(err.recover(e -> e.retryable() ? 99 : 0))
                .isEqualTo(Result.ok(99));

        String foldedOk = ok.fold(
                n -> "v" + n, e -> "e:" + e.eventCode().value());
        String foldedErr = err.fold(
                n -> "v" + n, e -> "e:" + e.eventCode().value());
        assertThat(foldedOk).isEqualTo("v7");
        assertThat(foldedErr).isEqualTo("e:NET_TIMEOUT");
        assertThat(invoked).isFalse();
    }

    @Test
    void fallbackAndThrowHelpersHandleOkAndErr() {
        AtomicBoolean called = new AtomicBoolean(false);
        Result<String> ok = Result.ok("val");
        Result<String> err = Result.err(ERR_A);

        assertThat(ok.orElse("fb")).isEqualTo("val");
        assertThat(err.orElse("fb")).isEqualTo("fb");

        assertThat(ok.orElseGet(() -> { called.set(true); return "fb"; }))
                .isEqualTo("val");
        assertThat(err.orElseGet(() -> "computed")).isEqualTo("computed");

        assertThat(ok.orElseThrow()).isEqualTo("val");
        assertThatThrownBy(err::orElseThrow)
                .isInstanceOf(IllegalStateException.class)
                .hasMessage("NET_TIMEOUT: upstream timed out");

        assertThat(ok.orElseThrow(e -> {
            called.set(true);
            return new IllegalArgumentException(e.summary());
        })).isEqualTo("val");
        assertThatThrownBy(() -> err.orElseThrow(
                e -> new IllegalArgumentException(e.eventCode().value())))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("NET_TIMEOUT");
        assertThat(called).isFalse();
    }

    @Test
    @NullUnmarked
    void nullFactoryAndCombinatorArgumentsAreRejected() {
        Result<String> ok = Result.ok("x");
        Result<String> err = Result.err(ERR_A);

        assertThatThrownBy(() -> Result.ok(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> Result.err(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ok.map(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ok.flatMap(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> err.mapError(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> err.recover(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ok.fold(null, e -> "e"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ok.fold(v -> "v", null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ok.orElse(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> err.orElseGet(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> err.orElseThrow(null))
                .isInstanceOf(NullPointerException.class);
    }

    @Test
    @NullUnmarked
    void nullMapperAndFallbackOutputsAreRejected() {
        Result<String> ok = Result.ok("x");
        Result<String> err = Result.err(ERR_A);

        assertThatThrownBy(() -> ok.map(s -> null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ok.flatMap(s -> null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> err.mapError(e -> null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> err.recover(e -> null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ok.fold(v -> null, e -> "e"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> err.fold(v -> "v", e -> null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> err.orElseGet(() -> null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> err.orElseThrow(e -> null))
                .isInstanceOf(NullPointerException.class);
    }

    @Property
    void satisfiesFunctorAndMonadLaws(@ForAll int value, @ForAll boolean isOk) {
        Result<Integer> m = isOk ? Result.ok(value) : Result.err(ERR_A);
        Function<Integer, Integer> f1 = n -> n ^ 0x5A5A;
        Function<Integer, String> g1 = n -> "v:" + n;

        assertThat(m.map(Function.identity())).isEqualTo(m);
        assertThat(m.map(f1).map(g1)).isEqualTo(m.map(f1.andThen(g1)));

        Function<Integer, Result<Integer>> f =
                n -> (n & 1) == 0 ? Result.ok(n / 2) : Result.err(ERR_B);
        Function<Integer, Result<String>> g =
                n -> n >= 0 ? Result.ok("+" + n) : Result.err(ERR_A);

        assertThat(Result.ok(value).flatMap(f)).isEqualTo(f.apply(value));
        assertThat(m.flatMap(Result::ok)).isEqualTo(m);
        assertThat(m.flatMap(f).flatMap(g))
                .isEqualTo(m.flatMap(x -> f.apply(x).flatMap(g)));
    }

    private static String render(Result<String> result) {
        return switch (result) {
            case Result.Ok<String>(var v) -> "OK:" + v;
            case Result.Err<String>(var e) -> "ERR:" + e.eventCode().value();
        };
    }
}
