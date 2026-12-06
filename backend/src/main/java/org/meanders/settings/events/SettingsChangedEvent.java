// REQ: REQ-27-004
package org.meanders.settings.events;

import java.util.Objects;
import java.util.Set;
import org.meanders.kernel.core.SchemaVersion;
import org.meanders.kernel.core.SiteId;

/** Immutable domain event emitted when site settings change (REQ-27-004). */
public record SettingsChangedEvent(
        SchemaVersion schemaVersion,
        SiteId siteId,
        long version,
        Set<String> changedKeys,
        boolean restartRequired) {

    public static final String LOGICAL_NAME = "settings.changed";
    public static final SchemaVersion SCHEMA_V1 = SchemaVersion.V1;

    public SettingsChangedEvent {
        Objects.requireNonNull(schemaVersion, "schemaVersion");
        Objects.requireNonNull(siteId, "siteId");
        if (version < 1L) {
            throw new IllegalArgumentException("version must be >= 1");
        }
        changedKeys = Set.copyOf(
                Objects.requireNonNull(changedKeys, "changedKeys"));
        if (changedKeys.isEmpty()) {
            throw new IllegalArgumentException("changedKeys must not be empty");
        }
    }

    public static SettingsChangedEvent of(
            SiteId siteId,
            long version,
            Set<String> changedKeys,
            boolean restartRequired) {
        return new SettingsChangedEvent(
                SCHEMA_V1, siteId, version, changedKeys, restartRequired);
    }
}
