// REQ: REQ-27-001
package org.meanders.settings.api;

import java.util.Collection;
import java.util.Map;
import java.util.Optional;
import java.util.Set;

/** Authoritative read-only lookup SPI for all Part 27 settings and flags. */
public interface SettingRegistry {

    Optional<SettingSpec> find(String key);

    Collection<SettingSpec> all();

    Set<String> keys();

    Map<String, SettingValue> defaults();

    Collection<SettingSpec> flagSpecs();
}
