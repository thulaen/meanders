// REQ: REQ-27-007
package org.meanders.settings.api;

import java.math.BigDecimal;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;
import org.meanders.settings.api.SettingValue.BoolVal;
import org.meanders.settings.api.SettingValue.DecimalVal;
import org.meanders.settings.api.SettingValue.EnumVal;
import org.meanders.settings.api.SettingValue.FlagVal;
import org.meanders.settings.api.SettingValue.IntListVal;
import org.meanders.settings.api.SettingValue.IntVal;
import org.meanders.settings.api.SettingValue.WallTimeVal;
import org.meanders.settings.api.SettingValue.WeekendTimeVal;

/** Closed typed Part 27 allowed-range constraints for setting values. */
public sealed interface SettingConstraint permits
        SettingConstraint.IntRange, SettingConstraint.DecimalRange,
        SettingConstraint.BoolType, SettingConstraint.FlagType,
        SettingConstraint.EnumValues, SettingConstraint.WallTimeRange,
        SettingConstraint.WeekendTimeRange, SettingConstraint.IntListRange {

    boolean accepts(SettingValue value);

    String describe();

    /** Inclusive integer range (min == max represents a fixed constant). */
    record IntRange(int min, int max) implements SettingConstraint {
        public IntRange {
            if (min > max) {
                throw new IllegalArgumentException("min > max");
            }
        }

        @Override public boolean accepts(SettingValue value) {
            return value instanceof IntVal iv
                    && iv.value() >= min && iv.value() <= max;
        }

        @Override public String describe() {
            return min == max ? min + " (fixed)" : min + " to " + max;
        }
    }

    /** Inclusive decimal range. */
    record DecimalRange(BigDecimal min, BigDecimal max)
            implements SettingConstraint {
        public DecimalRange {
            Objects.requireNonNull(min, "min");
            Objects.requireNonNull(max, "max");
            if (min.compareTo(max) > 0) {
                throw new IllegalArgumentException("min > max");
            }
        }

        @Override public boolean accepts(SettingValue value) {
            return value instanceof DecimalVal dv
                    && dv.value().compareTo(min) >= 0
                    && dv.value().compareTo(max) <= 0;
        }

        @Override public String describe() {
            return min.toPlainString() + " to " + max.toPlainString();
        }
    }

    /** Boolean constraint ({@code true} or {@code false}). */
    record BoolType() implements SettingConstraint {
        public static final BoolType INSTANCE = new BoolType();

        @Override public boolean accepts(SettingValue value) {
            return value instanceof BoolVal;
        }

        @Override public String describe() {
            return "true or false";
        }
    }

    /** Feature flag constraint ({@code on} or {@code off}). */
    record FlagType() implements SettingConstraint {
        public static final FlagType INSTANCE = new FlagType();

        @Override public boolean accepts(SettingValue value) {
            return value instanceof FlagVal;
        }

        @Override public String describe() {
            return "on or off";
        }
    }

    /** Finite set of allowed option strings. */
    record EnumValues(Set<String> allowed) implements SettingConstraint {
        public EnumValues {
            Objects.requireNonNull(allowed, "allowed");
            if (allowed.isEmpty()) {
                throw new IllegalArgumentException("allowed empty");
            }
            for (String option : allowed) {
                if (Objects.requireNonNull(option, "option").isBlank()) {
                    throw new IllegalArgumentException("blank option");
                }
            }
            allowed = Set.copyOf(allowed);
        }

        @Override public boolean accepts(SettingValue value) {
            return value instanceof EnumVal ev
                    && allowed.contains(ev.value());
        }

        @Override public String describe() {
            return allowed.stream().sorted()
                    .collect(Collectors.joining(" or "));
        }
    }

    /** Site-local wall clock range ({@code HH:mm}). */
    record WallTimeRange(LocalTime min, LocalTime max)
            implements SettingConstraint {
        private static final DateTimeFormatter HH_MM =
                DateTimeFormatter.ofPattern("HH:mm");

        public WallTimeRange {
            Objects.requireNonNull(min, "min");
            Objects.requireNonNull(max, "max");
            if (min.getSecond() != 0 || min.getNano() != 0
                    || max.getSecond() != 0 || max.getNano() != 0
                    || min.isAfter(max)) {
                throw new IllegalArgumentException("invalid wall time range");
            }
        }

        @Override public boolean accepts(SettingValue value) {
            return value instanceof WallTimeVal wv
                    && !wv.value().isBefore(min) && !wv.value().isAfter(max);
        }

        @Override public String describe() {
            return HH_MM.format(min) + " to " + HH_MM.format(max);
        }
    }

    /** Weekend wall clock range. */
    record WeekendTimeRange(WeekendTime min, WeekendTime max)
            implements SettingConstraint {
        public WeekendTimeRange {
            Objects.requireNonNull(min, "min");
            Objects.requireNonNull(max, "max");
            if (min.compareTo(max) > 0) {
                throw new IllegalArgumentException("min > max");
            }
        }

        @Override public boolean accepts(SettingValue value) {
            return value instanceof WeekendTimeVal wkv
                    && wkv.value().compareTo(min) >= 0
                    && wkv.value().compareTo(max) <= 0;
        }

        @Override public String describe() {
            return min.format() + " to " + max.format();
        }
    }

    /** Ordered bounded list of integers. */
    record IntListRange(
            int minSize, int maxSize, int minElement,
            int maxElement, boolean strictlyAscending)
            implements SettingConstraint {
        public IntListRange {
            if (minSize < 0 || minSize > maxSize || minElement > maxElement) {
                throw new IllegalArgumentException("invalid int list bounds");
            }
        }

        @Override public boolean accepts(SettingValue value) {
            if (!(value instanceof IntListVal ilv)) {
                return false;
            }
            List<Integer> vals = ilv.values();
            if (vals.size() < minSize || vals.size() > maxSize) {
                return false;
            }
            return validElements(vals);
        }

        private boolean validElements(List<Integer> vals) {
            for (int i = 0; i < vals.size(); i++) {
                int cur = vals.get(i);
                if (cur < minElement || cur > maxElement) {
                    return false;
                }
                if (i > 0 && !ordered(vals.get(i - 1), cur)) {
                    return false;
                }
            }
            return true;
        }

        private boolean ordered(int prev, int cur) {
            return strictlyAscending ? cur > prev : cur >= prev;
        }

        @Override public String describe() {
            String order = strictlyAscending
                    ? "strictly ascending"
                    : "ascending";
            return order + " integers in " + minElement + " to " + maxElement;
        }
    }
}
