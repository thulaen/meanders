// REQ: REQ-27-008
// REQ: REQ-32-006
package org.meanders.settings.internal;

import java.time.Clock;
import java.time.LocalDate;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.settings.api.FeatureFlagMeta;
import org.meanders.settings.api.FeatureFlagMeta.Lifecycle;
import org.meanders.settings.api.FeatureFlagMeta.Stage;
import org.meanders.settings.api.SettingRegistry;
import org.meanders.settings.api.SettingSpec;
import org.meanders.settings.api.SettingValue.FlagVal;
import org.springframework.stereotype.Component;

/** Registry of all 21 Part 27 OpenFeature flags and readiness checks. */
@Component
public final class OpenFeatureFlagCatalog {

    private static final LocalDate B2 = LocalDate.of(2027, 3, 31);
    private static final LocalDate B3 = LocalDate.of(2027, 6, 30);
    private static final LocalDate B4 = LocalDate.of(2027, 9, 30);
    private static final LocalDate B5 = LocalDate.of(2027, 12, 31);
    private final Map<String, FeatureFlagMeta> byKey;

    public OpenFeatureFlagCatalog() { this(defaultFlags()); }

    OpenFeatureFlagCatalog(List<FeatureFlagMeta> flags) {
        Map<String, FeatureFlagMeta> map = new LinkedHashMap<>();
        for (FeatureFlagMeta flag : flags) {
            if (map.put(flag.key(), flag) != null) {
                throw new IllegalArgumentException("duplicate: " + flag.key());
            }
        }
        this.byKey = Map.copyOf(map);
    }

    public Optional<FeatureFlagMeta> find(String key) {
        return Optional.ofNullable(byKey.get(Objects.requireNonNull(key)));
    }

    public Collection<FeatureFlagMeta> all() { return byKey.values(); }

    public Result<Integer> validateReadiness(
            SettingRegistry reg, Clock clock, Set<String> verifiedSwitches) {
        Objects.requireNonNull(reg, "reg");
        Objects.requireNonNull(clock, "clock");
        Objects.requireNonNull(verifiedSwitches, "verifiedSwitches");
        LocalDate today = LocalDate.now(clock);
        var regKeys = reg.flagSpecs().stream().map(SettingSpec::key)
                .sorted().toList();
        var catKeys = byKey.keySet().stream().sorted().toList();
        if (!regKeys.equals(catKeys)) {
            return Result.err(err("FLAGS.REGISTRY_MISMATCH",
                    "Flag metadata mismatches SettingRegistry", "catalog"));
        }
        for (FeatureFlagMeta meta : byKey.values()) {
            SettingSpec spec = reg.find(meta.key()).orElseThrow();
            if (((FlagVal) spec.defaultValue()).enabled()) {
                return Result.err(err("FLAGS.NON_OFF_DEFAULT",
                        "Flag must default off: " + meta.key(), meta.key()));
            }
            DomainError gateErr = checkLifecycle(meta, today, verifiedSwitches);
            if (gateErr != null) {
                return Result.err(gateErr);
            }
        }
        return Result.ok(byKey.size());
    }

    private static @Nullable DomainError checkLifecycle(
            FeatureFlagMeta meta, LocalDate today, Set<String> verified) {
        Lifecycle lc = meta.lifecycle();
        if (today.isAfter(lc.effectiveRemovalDate())) {
            return err("FLAGS.EXPIRED_REMOVAL_DATE",
                    "Flag passed removal date: " + meta.key(), meta.key());
        }
        if (lc.stage() == Stage.GRADUATE_AND_REMOVE
                && lc.m110KillSwitchRequired()
                && !verified.contains(meta.key())) {
            return err("FLAGS.KILL_SWITCH_UNVERIFIED",
                    "Missing M1.10 kill switch: " + meta.key(), meta.key());
        }
        return null;
    }

    private static DomainError err(String code, String msg, String key) {
        return SettingErrors.validation(code, msg, Map.of("flag", key));
    }

    private static List<FeatureFlagMeta> defaultFlags() {
        var flags = new java.util.ArrayList<FeatureFlagMeta>(21);
        flags.addAll(earlyFlags());
        flags.addAll(lateFlags());
        return List.copyOf(flags);
    }

    private static List<FeatureFlagMeta> earlyFlags() {
        return List.of(
            f("knowledge.rotate_embeddings", "knowledge", "RotatE", true, B5),
            f("knowledge.complex_embeddings", "knowledge", "ComplEx", true, B5),
            f("knowledge.temporal_graph", "knowledge", "Bitemporal", false, B2),
            f("knowledge.graphrag", "knowledge", "GraphRAG", true, B2),
            f("retrieval.lora_continual_learning",
                "retrieval", "LoRA CL", true, B2),
            f("retrieval.sparse_asymmetric", "retrieval", "Sparse", true, B5),
            f("methods.synthesis_loop", "meta", "Synthesis", true, B3),
            f("ranking.conformal_prediction", "ranking", "Conformal", true, B3),
            f("ranking.active_learning", "ranking", "ActiveLearn", true, B3),
            f("ranking.position_bias_ips", "ranking", "IPS bias", true, B3));
    }

    private static List<FeatureFlagMeta> lateFlags() {
        return List.of(
            f("ranking.pareto_autotuner", "ranking", "Pareto", true, B3),
            f("ranking.interleaving_eval", "ranking", "Interleave", true, B3),
            f("ranking.rlaif_judge", "ranking", "RLAIF judge", true, B3),
            f("ranking.reasoning_cascade", "ranking", "Cascade", true, B3),
            f("policy.smt_invariants", "policy", "Z3 SMT gate", false, B3),
            f("policy.owner_preference_model",
                "policy", "Pref model", true, B3),
            f("policy.process_reward_verifier",
                "policy", "Reward check", true, B3),
            f("search_model.world_model_mcts", "searchmodel", "MCTS", true, B3),
            f("search_model.synthetic_cold_start",
                "searchmodel", "Cold start", true, B3),
            f("aegis.episodic_memory", "aegis", "Episodic mem", true, B4),
            f("aegis.self_healing_loop", "operations", "Self-heal", true, B4));
    }

    private static FeatureFlagMeta f(
            String key, String owner, String purpose,
            boolean ks, LocalDate removal) {
        return new FeatureFlagMeta(key, owner, purpose,
                new Lifecycle(Stage.INTRODUCE, ks, removal, null, null));
    }
}
