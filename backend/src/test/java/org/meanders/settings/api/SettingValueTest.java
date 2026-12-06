// REQ: REQ-27-002
package org.meanders.settings.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.math.BigDecimal;
import java.time.DayOfWeek;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.List;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.IntRange;
import org.junit.jupiter.api.Test;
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

/** Unit and property tests for Part 27 setting value and policy types. */
class SettingValueTest {

    @Test
    void policyEnumsAndMetaValidateInputs() {
        assertThat(ChangeAuthority.OWNER_ADR.label()).isEqualTo("Owner (ADR)");
        assertThat(ChangeAuthority.OWNER.label()).isEqualTo("Owner");
        assertThat(ChangeAuthority.OPERATOR.label()).isEqualTo("Operator");
        assertThat(RangeStatus.APPROVED.label()).isEqualTo("approved");
        assertThat(RangeStatus.STATED.label()).isEqualTo("stated");
        assertThat(RangeStatus.PROPOSED.label()).isEqualTo("proposed");

        var policy = new SettingPolicy(
                ChangeAuthority.OWNER, RestartPolicy.HOT, RangeStatus.APPROVED);
        var meta = new Meta("seconds", policy);
        assertThat(meta.unit()).isEqualTo("seconds");
        assertThat(meta.policy()).isEqualTo(policy);
        assertThatThrownBy(() -> new Meta("   ", policy))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void weekendTimeParsesFormatsOrdersAndRejectsInvalidInputs() {
        WeekendTime sat = WeekendTime.parse("saturday 18:00");
        WeekendTime sun = WeekendTime.parse("  Sunday 23:59 ");
        WeekendTime mon = WeekendTime.parse("MONDAY 04:00");

        assertThat(sat.format()).isEqualTo("Saturday 18:00");
        assertThat(sun.format()).isEqualTo("Sunday 23:59");
        assertThat(mon.format()).isEqualTo("Monday 04:00");
        assertThat(sat).isLessThan(sun);
        assertThat(sun).isLessThan(mon);
        assertThat(sat.minutesFromSaturdayMidnight()).isEqualTo(18 * 60);
        assertThat(sun.minutesFromSaturdayMidnight())
                .isEqualTo(1440 + 23 * 60 + 59);
        assertThat(mon.minutesFromSaturdayMidnight())
                .isEqualTo(2 * 1440 + 4 * 60);

        assertThatThrownBy(() -> new WeekendTime(
                DayOfWeek.TUESDAY, LocalTime.of(12, 0)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WeekendTime(
                DayOfWeek.SATURDAY, LocalTime.of(12, 0, 1)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WeekendTime(
                DayOfWeek.SATURDAY, LocalTime.of(12, 0, 0, 5)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> WeekendTime.parse("Saturday"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> WeekendTime.parse("Friday 22:00"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> WeekendTime.parse("Saturday 25:00"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> WeekendTime.parse("1day 22:00"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThat(sat.toString()).contains("SATURDAY");
        assertThat(sat).isEqualTo(WeekendTime.parse("saturday 18:00"));
        assertThat(sat.hashCode())
                .isEqualTo(WeekendTime.parse("saturday 18:00").hashCode());
    }

    @Test
    void settingValueVariantsFormatAndValidate() {
        assertThat(new IntVal(42).displayValue()).isEqualTo("42");
        assertThat(new BoolVal(true).displayValue()).isEqualTo("true");
        assertThat(new BoolVal(false).displayValue()).isEqualTo("false");
        assertThat(new FlagVal(true).displayValue()).isEqualTo("on");
        assertThat(new FlagVal(false).displayValue()).isEqualTo("off");
        assertThat(new EnumVal("BALANCED").displayValue())
                .isEqualTo("BALANCED");
        assertThat(new WallTimeVal(LocalTime.of(1, 5)).displayValue())
                .isEqualTo("01:05");
        assertThat(new WeekendTimeVal(WeekendTime.parse("Saturday 22:00"))
                .displayValue()).isEqualTo("Saturday 22:00");

        var mutable = new ArrayList<>(List.of(5, 15, 45));
        var listVal = new IntListVal(mutable);
        mutable.add(99);
        assertThat(listVal.values()).containsExactly(5, 15, 45);
        assertThat(listVal.displayValue()).isEqualTo("[5, 15, 45]");

        assertThatThrownBy(() -> new EnumVal(" "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WallTimeVal(LocalTime.of(1, 0, 30)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WallTimeVal(LocalTime.of(1, 0, 0, 1)))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void settingValueEqualsHashCodeAndToString() {
        var e1 = new EnumVal("BALANCED");
        var w1 = new WallTimeVal(LocalTime.of(1, 5));
        var wk1 = new WeekendTimeVal(WeekendTime.parse("Saturday 22:00"));
        assertThat(List.of(new IntVal(42), new BoolVal(true),
                new FlagVal(true), e1, w1, wk1).toString())
                .contains("BALANCED");
        assertThat(e1).isEqualTo(new EnumVal("BALANCED"));
        assertThat(w1).isEqualTo(new WallTimeVal(LocalTime.of(1, 5)));
        assertThat(wk1).isEqualTo(
                new WeekendTimeVal(WeekendTime.parse("Saturday 22:00")));
        assertThat(e1.hashCode()).isEqualTo(new EnumVal("BALANCED").hashCode());
        assertThat(w1.hashCode())
                .isEqualTo(new WallTimeVal(LocalTime.of(1, 5)).hashCode());
        assertThat(wk1.hashCode()).isEqualTo(
                new WeekendTimeVal(WeekendTime.parse("Saturday 22:00"))
                        .hashCode());
    }

    @Test
    void decimalValComparesNumericallyAcrossScalesAndZeros() {
        var a = new DecimalVal(new BigDecimal("13.0"));
        var b = new DecimalVal(new BigDecimal("13.00"));
        var c = new DecimalVal(new BigDecimal("13.5"));
        var z1 = new DecimalVal(new BigDecimal("0.0"));
        var z2 = new DecimalVal(new BigDecimal("0.000"));

        assertThat(a).isEqualTo(b);
        assertThat(a.hashCode()).isEqualTo(b.hashCode());
        assertThat(a.hashCode()).isNotEqualTo(c.hashCode());
        assertThat(a).isNotEqualTo(c);
        assertThat(a).isNotEqualTo("not-a-decimal");
        assertThat(a).isNotEqualTo(null);
        assertThat(a.displayValue()).isEqualTo("13.0");
        assertThat(a.toString()).contains("13.0");
        assertThat(z1).isEqualTo(z2);
        assertThat(z1.hashCode()).isEqualTo(z2.hashCode());
        assertThat(WeekendTime.parse("Sunday   00:00").format())
                .isEqualTo("Sunday 00:00");
    }

    @Property
    void weekendTimeOrderingMatchesMinutesFromSaturdayMidnight(
            @ForAll @IntRange(min = 0, max = 4319) int mins1,
            @ForAll @IntRange(min = 0, max = 4319) int mins2) {
        DayOfWeek[] days = {
                DayOfWeek.SATURDAY, DayOfWeek.SUNDAY, DayOfWeek.MONDAY
        };
        var t1 = new WeekendTime(
                days[mins1 / 1440],
                LocalTime.of((mins1 % 1440) / 60, mins1 % 60));
        var t2 = new WeekendTime(
                days[mins2 / 1440],
                LocalTime.of((mins2 % 1440) / 60, mins2 % 60));
        int cmp = Integer.compare(
                t1.minutesFromSaturdayMidnight(),
                t2.minutesFromSaturdayMidnight());
        assertThat(Integer.signum(t1.compareTo(t2)))
                .isEqualTo(Integer.signum(cmp));
    }
}
