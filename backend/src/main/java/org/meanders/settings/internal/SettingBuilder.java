// REQ: REQ-27-001
package org.meanders.settings.internal;

import static org.meanders.settings.api.SettingPolicy.ChangeAuthority.OPERATOR;
import static org.meanders.settings.api.SettingPolicy.ChangeAuthority.OWNER;
import static org.meanders.settings.api.SettingPolicy.ChangeAuthority.OWNER_ADR;
import static org.meanders.settings.api.SettingPolicy.RangeStatus.APPROVED;
import static org.meanders.settings.api.SettingPolicy.RangeStatus.PROPOSED;
import static org.meanders.settings.api.SettingPolicy.RangeStatus.STATED;
import static org.meanders.settings.api.SettingPolicy.RestartPolicy.HOT;
import org.meanders.settings.api.SettingPolicy.RestartPolicy;

import java.math.BigDecimal;
import java.time.LocalTime;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import org.meanders.settings.api.SettingConstraint;
import org.meanders.settings.api.SettingConstraint.BoolType;
import org.meanders.settings.api.SettingConstraint.DecimalRange;
import org.meanders.settings.api.SettingConstraint.EnumValues;
import org.meanders.settings.api.SettingConstraint.FlagType;
import org.meanders.settings.api.SettingConstraint.IntRange;
import org.meanders.settings.api.SettingConstraint.WallTimeRange;
import org.meanders.settings.api.SettingPolicy;
import org.meanders.settings.api.SettingPolicy.Meta;
import org.meanders.settings.api.SettingSpec;
import org.meanders.settings.api.SettingValue;
import org.meanders.settings.api.SettingValue.BoolVal;
import org.meanders.settings.api.SettingValue.DecimalVal;
import org.meanders.settings.api.SettingValue.EnumVal;
import org.meanders.settings.api.SettingValue.FlagVal;
import org.meanders.settings.api.SettingValue.IntVal;
import org.meanders.settings.api.SettingValue.WallTimeVal;

/** Package-private builder for Part 27 setting catalog rows (<= 5 params). */
final class SettingBuilder {

    static final SettingPolicy O_H_A =
            new SettingPolicy(OWNER, HOT, APPROVED);
    static final SettingPolicy O_H_S =
            new SettingPolicy(OWNER, HOT, STATED);
    static final SettingPolicy O_H_P =
            new SettingPolicy(OWNER, HOT, PROPOSED);
    static final SettingPolicy O_R_A =
            new SettingPolicy(OWNER, RestartPolicy.RESTART_REQUIRED, APPROVED);
    static final SettingPolicy OA_H_A =
            new SettingPolicy(OWNER_ADR, HOT, APPROVED);
    static final SettingPolicy OA_H_P =
            new SettingPolicy(OWNER_ADR, HOT, PROPOSED);
    static final SettingPolicy OA_R_A = new SettingPolicy(
            OWNER_ADR, RestartPolicy.RESTART_REQUIRED, APPROVED);
    static final SettingPolicy OA_R_S = new SettingPolicy(
            OWNER_ADR, RestartPolicy.RESTART_REQUIRED, STATED);
    static final SettingPolicy OA_R_P = new SettingPolicy(
            OWNER_ADR, RestartPolicy.RESTART_REQUIRED, PROPOSED);
    static final SettingPolicy OP_H_A =
            new SettingPolicy(OPERATOR, HOT, APPROVED);
    static final SettingPolicy OP_H_P =
            new SettingPolicy(OPERATOR, HOT, PROPOSED);

    record IntB(int def, int min, int max) {}
    record DecB(String def, String min, String max) {}

    private final Map<String, SettingSpec> map = new LinkedHashMap<>();

    static IntB r(int def, int min, int max) {
        return new IntB(def, min, max);
    }

    static DecB d(String def, String min, String max) {
        return new DecB(def, min, max);
    }

    void i(String k, int part, IntB b, String unit, SettingPolicy p) {
        put(new SettingSpec(k, part, new IntVal(b.def()),
                new IntRange(b.min(), b.max()), new Meta(unit, p)));
    }

    void dec(String k, int part, DecB b, String unit, SettingPolicy p) {
        put(new SettingSpec(k, part, new DecimalVal(new BigDecimal(b.def())),
                new DecimalRange(
                        new BigDecimal(b.min()), new BigDecimal(b.max())),
                new Meta(unit, p)));
    }

    void flag(String k, int part) {
        put(new SettingSpec(k, part, new FlagVal(false), FlagType.INSTANCE,
                new Meta("flag", O_H_S)));
    }

    void bool(String k, int part, boolean def, SettingPolicy p) {
        put(new SettingSpec(k, part, new BoolVal(def), BoolType.INSTANCE,
                new Meta("boolean", p)));
    }

    void opt(
            String k, int part, String def, Set<String> opts,
            SettingPolicy p) {
        put(new SettingSpec(k, part, new EnumVal(def), new EnumValues(opts),
                new Meta(opts.size() == 1 ? "preset" : "mode", p)));
    }

    void wall(String k, int part, String def, SettingPolicy p) {
        put(new SettingSpec(k, part, new WallTimeVal(LocalTime.parse(def)),
                new WallTimeRange(LocalTime.MIN, LocalTime.of(23, 59)),
                new Meta("local wall time", p)));
    }

    void custom(
            String k, int part, SettingValue def,
            SettingConstraint c, Meta meta) {
        put(new SettingSpec(k, part, def, c, meta));
    }

    private void put(SettingSpec spec) {
        if (map.putIfAbsent(spec.key(), spec) != null) {
            throw new IllegalStateException("duplicate key: " + spec.key());
        }
    }

    Map<String, SettingSpec> build() {
        return Map.copyOf(map);
    }
}
