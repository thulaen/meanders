// REQ: REQ-27-007
package org.meanders.settings.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.math.BigDecimal;
import java.time.LocalTime;
import java.util.List;
import java.util.Set;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.IntRange;
import org.junit.jupiter.api.Test;
import org.meanders.settings.api.SettingConstraint.BoolType;
import org.meanders.settings.api.SettingConstraint.DecimalRange;
import org.meanders.settings.api.SettingConstraint.EnumValues;
import org.meanders.settings.api.SettingConstraint.FlagType;
import org.meanders.settings.api.SettingConstraint.IntListRange;
import org.meanders.settings.api.SettingConstraint.WallTimeRange;
import org.meanders.settings.api.SettingConstraint.WeekendTimeRange;
import org.meanders.settings.api.SettingPolicy.ChangeAuthority;
import org.meanders.settings.api.SettingPolicy.Meta;
import org.meanders.settings.api.SettingPolicy.RangeStatus;
import org.meanders.settings.api.SettingPolicy.RestartPolicy;
import org.meanders.settings.api.SettingValue.BoolVal;
import org.meanders.settings.api.SettingValue.DecimalVal;
import org.meanders.settings.api.SettingValue.EnumVal;
import org.meanders.settings.api.SettingValue.FlagVal;
import org.meanders.settings.api.SettingValue.IntListVal;
import org.meanders.settings.api.SettingValue.IntVal;
import org.meanders.settings.api.SettingValue.WallTimeVal;
import org.meanders.settings.api.SettingValue.WeekendTimeVal;

/** Unit and property tests for SettingConstraint and SettingSpec. */
class SettingConstraintTest {

    private static final Meta META = new Meta("units", new SettingPolicy(
            ChangeAuthority.OWNER, RestartPolicy.HOT, RangeStatus.APPROVED));

    @Test
    void intAndDecimalRangesValidateBoundsAndTypes() {
        var fixed = new SettingConstraint.IntRange(10, 10);
        assertThat(fixed.accepts(new IntVal(10))).isTrue();
        assertThat(fixed.accepts(new IntVal(9))).isFalse();
        assertThat(fixed.accepts(new IntVal(11))).isFalse();
        assertThat(fixed.accepts(new BoolVal(true))).isFalse();
        assertThat(fixed.describe()).isEqualTo("10 (fixed)");

        var range = new SettingConstraint.IntRange(1, 20);
        assertThat(range.describe()).isEqualTo("1 to 20");
        assertThatThrownBy(() -> new SettingConstraint.IntRange(5, 4))
                .isInstanceOf(IllegalArgumentException.class);

        var dec = new DecimalRange(
                new BigDecimal("0.50"), new BigDecimal("0.99"));
        assertThat(dec.accepts(new DecimalVal(new BigDecimal("0.50"))))
                .isTrue();
        assertThat(dec.accepts(new DecimalVal(new BigDecimal("0.99"))))
                .isTrue();
        assertThat(dec.accepts(new DecimalVal(new BigDecimal("0.49"))))
                .isFalse();
        assertThat(dec.accepts(new DecimalVal(new BigDecimal("1.00"))))
                .isFalse();
        assertThat(dec.accepts(new IntVal(1))).isFalse();
        assertThat(dec.describe()).isEqualTo("0.50 to 0.99");
        assertThatThrownBy(() -> new DecimalRange(
                BigDecimal.ONE, BigDecimal.ZERO))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void boolFlagEnumAndTimeConstraintsValidateBounds() {
        assertThat(BoolType.INSTANCE.accepts(new BoolVal(true))).isTrue();
        assertThat(BoolType.INSTANCE.accepts(new FlagVal(true))).isFalse();
        assertThat(BoolType.INSTANCE.describe()).isEqualTo("true or false");
        assertThat(FlagType.INSTANCE.accepts(new FlagVal(false))).isTrue();
        assertThat(FlagType.INSTANCE.accepts(new BoolVal(false))).isFalse();
        assertThat(FlagType.INSTANCE.describe()).isEqualTo("on or off");

        var enums = new EnumValues(Set.of("doc-only", "asymmetric"));
        assertThat(enums.accepts(new EnumVal("doc-only"))).isTrue();
        assertThat(enums.accepts(new EnumVal("other"))).isFalse();
        assertThat(enums.accepts(new IntVal(1))).isFalse();
        assertThat(enums.describe()).isEqualTo("asymmetric or doc-only");
        assertThatThrownBy(() -> new EnumValues(Set.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new EnumValues(Set.of(" ")))
                .isInstanceOf(IllegalArgumentException.class);

        var wall = new WallTimeRange(
                LocalTime.of(1, 0), LocalTime.of(6, 0));
        assertThat(wall.accepts(new WallTimeVal(LocalTime.of(1, 0)))).isTrue();
        assertThat(wall.accepts(new WallTimeVal(LocalTime.of(6, 0)))).isTrue();
        assertThat(wall.accepts(new WallTimeVal(LocalTime.of(0, 59))))
                .isFalse();
        assertThat(wall.accepts(new WallTimeVal(LocalTime.of(6, 1))))
                .isFalse();
        assertThat(wall.accepts(new IntVal(1))).isFalse();
        assertThat(wall.describe()).isEqualTo("01:00 to 06:00");
    }

    @Test
    void wallAndWeekendTimeRejectInvalidRangesAndValues() {
        assertThatThrownBy(() -> new WallTimeRange(
                LocalTime.of(1, 0, 1), LocalTime.of(2, 0)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WallTimeRange(
                LocalTime.of(1, 0, 0, 1), LocalTime.of(2, 0)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WallTimeRange(
                LocalTime.of(1, 0), LocalTime.of(2, 0, 1)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WallTimeRange(
                LocalTime.of(1, 0), LocalTime.of(2, 0, 0, 1)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WallTimeRange(
                LocalTime.of(3, 0), LocalTime.of(2, 0)))
                .isInstanceOf(IllegalArgumentException.class);

        WeekendTime sat = WeekendTime.parse("Saturday 18:00");
        WeekendTime sun = WeekendTime.parse("Sunday 22:00");
        var wk = new WeekendTimeRange(sat, sun);
        assertThat(wk.accepts(new WeekendTimeVal(sat))).isTrue();
        assertThat(wk.accepts(new WeekendTimeVal(sun))).isTrue();
        assertThat(wk.accepts(new WeekendTimeVal(
                WeekendTime.parse("Saturday 17:59")))).isFalse();
        assertThat(wk.accepts(new WeekendTimeVal(
                WeekendTime.parse("Monday 00:00")))).isFalse();
        assertThat(wk.accepts(new IntVal(1))).isFalse();
        assertThat(wk.describe())
                .isEqualTo("Saturday 18:00 to Sunday 22:00");
        assertThatThrownBy(() -> new WeekendTimeRange(sun, sat))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void intListRangeValidatesSizeBoundsAndOrdering() {
        var strict = new IntListRange(4, 4, 50, 98, true);
        assertThat(strict.accepts(new IntListVal(List.of(50, 82, 88, 98))))
                .isTrue();
        assertThat(strict.accepts(new IntListVal(List.of(75, 75, 88, 93))))
                .isFalse();
        assertThat(strict.accepts(new IntListVal(List.of(82, 75, 88, 93))))
                .isFalse();
        assertThat(strict.accepts(new IntListVal(List.of(49, 82, 88, 93))))
                .isFalse();
        assertThat(strict.accepts(new IntListVal(List.of(75, 82, 88, 99))))
                .isFalse();
        assertThat(strict.accepts(new IntListVal(List.of(75, 82, 88))))
                .isFalse();
        assertThat(strict.accepts(new IntListVal(List.of(50, 60, 70, 80, 90))))
                .isFalse();
        assertThat(strict.accepts(new IntVal(1))).isFalse();
        assertThat(strict.describe())
                .isEqualTo("strictly ascending integers in 50 to 98");

        var nonStrict = new IntListRange(0, 9, 1, 3600, false);
        assertThat(nonStrict.accepts(new IntListVal(List.of()))).isTrue();
        assertThat(nonStrict.accepts(new IntListVal(List.of(5, 5, 3600))))
                .isTrue();
        assertThat(nonStrict.accepts(new IntListVal(List.of(15, 5))))
                .isFalse();
        assertThat(nonStrict.describe())
                .isEqualTo("ascending integers in 1 to 3600");
    }

    @Test
    void intListRangeAndSettingSpecRejectInvalidDefinitions() {
        assertThatThrownBy(() -> new IntListRange(-1, 4, 1, 10, true))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new IntListRange(5, 4, 1, 10, true))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new IntListRange(1, 4, 10, 5, true))
                .isInstanceOf(IllegalArgumentException.class);

        var spec = new SettingSpec("knowledge.graphrag", 6,
                new FlagVal(false), FlagType.INSTANCE, META);
        assertThat(spec.isFlag()).isTrue();
        assertThat(spec.toString()).contains("knowledge.graphrag");
        assertThat(spec).isEqualTo(new SettingSpec("knowledge.graphrag", 6,
                new FlagVal(false), FlagType.INSTANCE, META));
        assertThat(spec.hashCode()).isEqualTo(new SettingSpec(
                "knowledge.graphrag", 6,
                new FlagVal(false), FlagType.INSTANCE, META).hashCode());
        var nonFlag = new SettingSpec("holdout.share_pct", 1,
                new IntVal(5), new SettingConstraint.IntRange(1, 20), META);
        assertThat(nonFlag.isFlag()).isFalse();

        assertThatThrownBy(() -> new SettingSpec(
                "BadKey", 1, new IntVal(5),
                new SettingConstraint.IntRange(1, 20), META))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new SettingSpec(
                "holdout.share_pct", 0, new IntVal(5),
                new SettingConstraint.IntRange(1, 20), META))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new SettingSpec(
                "holdout.share_pct", 1, new IntVal(99),
                new SettingConstraint.IntRange(1, 20), META))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void constraintsImplementRecordEqualityHashCodeAndToString() {
        var fixed = new SettingConstraint.IntRange(10, 10);
        var dec = new DecimalRange(
                new BigDecimal("0.50"), new BigDecimal("0.99"));
        var enums = new EnumValues(Set.of("doc-only", "asymmetric"));
        var wall = new WallTimeRange(LocalTime.of(1, 0), LocalTime.of(6, 0));
        var sat = WeekendTime.parse("Saturday 18:00");
        var sun = WeekendTime.parse("Sunday 22:00");
        var wk = new WeekendTimeRange(sat, sun);
        var strict = new IntListRange(4, 4, 50, 98, true);

        assertThat(List.of(fixed, dec, enums, wall, wk, strict).toString())
                .contains("IntRange");
        assertThat(fixed).isEqualTo(new SettingConstraint.IntRange(10, 10));
        assertThat(fixed.hashCode())
                .isEqualTo(new SettingConstraint.IntRange(10, 10).hashCode());
        assertThat(dec).isEqualTo(new DecimalRange(
                new BigDecimal("0.50"), new BigDecimal("0.99")));
        assertThat(enums).isEqualTo(
                new EnumValues(Set.of("doc-only", "asymmetric")));
        assertThat(wall).isEqualTo(
                new WallTimeRange(LocalTime.of(1, 0), LocalTime.of(6, 0)));
        assertThat(wk).isEqualTo(new WeekendTimeRange(sat, sun));
        assertThat(strict).isEqualTo(new IntListRange(4, 4, 50, 98, true));
    }

    @Property
    void intRangeAcceptsIffWithinInclusiveBounds(
            @ForAll @IntRange(min = 10, max = 50) int candidate) {
        var range = new SettingConstraint.IntRange(20, 40);
        boolean expected = candidate >= 20 && candidate <= 40;
        assertThat(range.accepts(new IntVal(candidate))).isEqualTo(expected);
    }
}
