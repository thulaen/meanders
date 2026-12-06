// REQ: REQ-27-002
package org.meanders.settings.api;

import java.math.BigDecimal;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Objects;
import java.util.stream.Collectors;
import org.jspecify.annotations.Nullable;

/** Closed typed representation of all Part 27 setting value kinds. */
public sealed interface SettingValue permits
        SettingValue.IntVal, SettingValue.DecimalVal,
        SettingValue.BoolVal, SettingValue.FlagVal,
        SettingValue.EnumVal, SettingValue.WallTimeVal,
        SettingValue.WeekendTimeVal, SettingValue.IntListVal {

    String displayValue();

    /** Integer setting value. */
    record IntVal(int value) implements SettingValue {
        @Override public String displayValue() {
            return Integer.toString(value);
        }
    }

    /** Exact decimal setting value (numeric equality via compareTo). */
    record DecimalVal(BigDecimal value) implements SettingValue {
        public DecimalVal {
            Objects.requireNonNull(value, "value");
        }

        @Override public String displayValue() {
            return value.toPlainString();
        }

        @Override public boolean equals(@Nullable Object other) {
            return other instanceof DecimalVal that
                    && value.compareTo(that.value) == 0;
        }

        @Override public int hashCode() {
            return value.stripTrailingZeros().hashCode();
        }
    }

    /** Boolean setting value. */
    record BoolVal(boolean value) implements SettingValue {
        @Override public String displayValue() {
            return Boolean.toString(value);
        }
    }

    /** OpenFeature flag value ({@code "on"} or {@code "off"}). */
    record FlagVal(boolean enabled) implements SettingValue {
        @Override public String displayValue() {
            return enabled ? "on" : "off";
        }
    }

    /** Enumerated string option setting value. */
    record EnumVal(String value) implements SettingValue {
        public EnumVal {
            if (Objects.requireNonNull(value, "value").isBlank()) {
                throw new IllegalArgumentException(
                        "enum value must not be blank");
            }
        }

        @Override public String displayValue() {
            return value;
        }
    }

    /** Site-local wall clock time ({@code HH:mm}). */
    record WallTimeVal(LocalTime value) implements SettingValue {
        private static final DateTimeFormatter HH_MM =
                DateTimeFormatter.ofPattern("HH:mm");

        public WallTimeVal {
            Objects.requireNonNull(value, "value");
            if (value.getSecond() != 0 || value.getNano() != 0) {
                throw new IllegalArgumentException(
                        "wall time must have minute precision");
            }
        }

        @Override public String displayValue() {
            return HH_MM.format(value);
        }
    }

    /** Weekend window wall time. */
    record WeekendTimeVal(WeekendTime value) implements SettingValue {
        public WeekendTimeVal {
            Objects.requireNonNull(value, "value");
        }

        @Override public String displayValue() {
            return value.format();
        }
    }

    /** Ordered list of integers (thresholds or retry delays). */
    record IntListVal(List<Integer> values) implements SettingValue {
        public IntListVal {
            Objects.requireNonNull(values, "values");
            for (Integer item : values) {
                Objects.requireNonNull(item, "list element");
            }
            values = List.copyOf(values);
        }

        @Override public String displayValue() {
            return values.stream()
                    .map(String::valueOf)
                    .collect(Collectors.joining(", ", "[", "]"));
        }
    }
}
