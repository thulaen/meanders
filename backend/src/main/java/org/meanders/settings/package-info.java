// REQ: REQ-27-002
@NullMarked
@ApplicationModule(
        displayName = "settings",
        allowedDependencies = {
                "kernel", "kernel::core", "kernel::error",
                "security", "security::api",
                "observability", "observability::api"
        })
package org.meanders.settings;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
