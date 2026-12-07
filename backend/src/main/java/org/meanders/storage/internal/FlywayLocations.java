// REQ: REQ-32-001
// REQ: REQ-25-007
package org.meanders.storage.internal;

import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.regex.Pattern;

/** Per-module Flyway locations under classpath:db/migration. */
public final class FlywayLocations {

    private static final Pattern MODULE_NAME =
            Pattern.compile("[a-z][a-z0-9_]*");

    /** Creates a stateless helper (all behaviour is static). */
    public FlywayLocations() {
    }

    /** Module schemas owning migrations, in layer order. */
    public static final List<String> MODULES = List.of(
            "settings", "observability", "outbox", "jobs",
            "operations");

    /** Location prefix shared with StorageConfig. */
    public static final String PREFIX = "classpath:db/migration/";

    /** Flyway location for one module schema. */
    public static String forModule(String module) {
        Objects.requireNonNull(module, "module");
        if (!MODULE_NAME.matcher(module).matches()) {
            throw new IllegalArgumentException(
                    "module must match [a-z][a-z0-9_]*");
        }
        return PREFIX + module;
    }

    /** All per-module Flyway locations in layer order. */
    public static List<String> all() {
        List<String> locations = new ArrayList<>(MODULES.size());
        for (String module : MODULES) {
            locations.add(forModule(module));
        }
        return List.copyOf(locations);
    }
}
