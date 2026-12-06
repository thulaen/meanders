// REQ: REQ-25-006
// REQ: REQ-28-001
package org.meanders.kernel.error;

import java.util.Objects;
import java.util.Optional;
import java.util.function.Function;
import java.util.function.Supplier;

/** Closed functional outcome type carrying a value or a DomainError. */
public sealed interface Result<T> permits Result.Ok, Result.Err {

    record Ok<T>(T value) implements Result<T> {
        public Ok { Objects.requireNonNull(value, "value"); }
    }
    record Err<T>(DomainError error) implements Result<T> {
        public Err { Objects.requireNonNull(error, "error"); }
    }

    static <T> Result<T> ok(T value) { return new Ok<>(value); }
    static <T> Result<T> err(DomainError error) { return new Err<>(error); }
    default boolean isOk() { return this instanceof Ok<?>; }
    default boolean isErr() { return this instanceof Err<?>; }

    default Optional<T> valueOption() {
        return switch (this) {
            case Ok<T>(var v) -> Optional.of(v);
            case Err<T> _ -> Optional.empty();
        };
    }
    default Optional<DomainError> errorOption() {
        return switch (this) {
            case Ok<T> _ -> Optional.empty();
            case Err<T>(var e) -> Optional.of(e);
        };
    }
    default <U> Result<U> map(Function<? super T, ? extends U> mapper) {
        Objects.requireNonNull(mapper, "mapper");
        return switch (this) {
            case Ok<T>(var v) -> Result.ok(mapper.apply(v));
            case Err<T>(var e) -> Result.err(e);
        };
    }
    default <U> Result<U> flatMap(
            Function<? super T, ? extends Result<U>> mapper) {
        Objects.requireNonNull(mapper, "mapper");
        return switch (this) {
            case Ok<T>(var v) -> Objects.requireNonNull(
                    mapper.apply(v), "mappedResult");
            case Err<T>(var e) -> Result.err(e);
        };
    }
    default Result<T> mapError(
            Function<? super DomainError, ? extends DomainError> mapper) {
        Objects.requireNonNull(mapper, "mapper");
        return switch (this) {
            case Ok<T> _ -> this;
            case Err<T>(var e) -> Result.err(mapper.apply(e));
        };
    }
    default Result<T> recover(
            Function<? super DomainError, ? extends T> recovery) {
        Objects.requireNonNull(recovery, "recovery");
        return switch (this) {
            case Ok<T> _ -> this;
            case Err<T>(var e) -> Result.ok(recovery.apply(e));
        };
    }
    default <U> U fold(
            Function<? super T, ? extends U> onOk,
            Function<? super DomainError, ? extends U> onErr) {
        Objects.requireNonNull(onOk, "onOk");
        Objects.requireNonNull(onErr, "onErr");
        return switch (this) {
            case Ok<T>(var v) -> Objects.requireNonNull(
                    onOk.apply(v), "onOkResult");
            case Err<T>(var e) -> Objects.requireNonNull(
                    onErr.apply(e), "onErrResult");
        };
    }
    default T orElse(T fallback) {
        Objects.requireNonNull(fallback, "fallback");
        return switch (this) {
            case Ok<T>(var v) -> v;
            case Err<T> _ -> fallback;
        };
    }
    default T orElseGet(Supplier<? extends T> fallback) {
        Objects.requireNonNull(fallback, "fallback");
        return switch (this) {
            case Ok<T>(var v) -> v;
            case Err<T> _ -> Objects.requireNonNull(
                    fallback.get(), "fallbackValue");
        };
    }
    default T orElseThrow() {
        return switch (this) {
            case Ok<T>(var v) -> v;
            case Err<T>(var e) -> throw new IllegalStateException(
                    e.eventCode().value() + ": " + e.summary());
        };
    }
    default <X extends Throwable> T orElseThrow(
            Function<? super DomainError, ? extends X> mapper) throws X {
        Objects.requireNonNull(mapper, "mapper");
        return switch (this) {
            case Ok<T>(var v) -> v;
            case Err<T>(var e) -> throw Objects.requireNonNull(
                    mapper.apply(e), "mappedException");
        };
    }
}
