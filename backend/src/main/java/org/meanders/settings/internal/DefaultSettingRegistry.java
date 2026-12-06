// REQ: REQ-27-001
package org.meanders.settings.internal;

import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import org.meanders.settings.api.SettingRegistry;
import org.meanders.settings.api.SettingSpec;
import org.meanders.settings.api.SettingValue;
import org.springframework.stereotype.Component;

/** Canonical Part 27 SettingRegistry backed by Parts 1-34 catalog entries. */
@Component
public final class DefaultSettingRegistry implements SettingRegistry {

    private final Map<String, SettingSpec> specs;
    private final Map<String, SettingValue> defaults;
    private final List<SettingSpec> flags;

    public DefaultSettingRegistry() {
        var builder = new SettingBuilder();
        Part27CatalogPart1To8.register(builder);
        Part27CatalogPart9To34.register(builder);
        this.specs = builder.build();
        Map<String, SettingValue> defMap = new LinkedHashMap<>();
        for (SettingSpec spec : specs.values()) {
            defMap.put(spec.key(), spec.defaultValue());
        }
        this.defaults = Map.copyOf(defMap);
        this.flags = specs.values().stream()
                .filter(SettingSpec::isFlag).toList();
    }

    @Override
    public Optional<SettingSpec> find(String key) {
        return Optional.ofNullable(
                specs.get(Objects.requireNonNull(key, "key")));
    }

    @Override
    public Collection<SettingSpec> all() {
        return List.copyOf(specs.values());
    }

    @Override
    public Set<String> keys() {
        return Set.copyOf(specs.keySet());
    }

    @Override
    public Map<String, SettingValue> defaults() {
        return Map.copyOf(defaults);
    }

    @Override
    public Collection<SettingSpec> flagSpecs() {
        return List.copyOf(flags);
    }
}
