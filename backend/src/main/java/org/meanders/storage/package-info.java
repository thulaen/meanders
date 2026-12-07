// REQ: REQ-25-007
@NullMarked
@ApplicationModule(
        displayName = "storage",
        allowedDependencies = {
                "kernel", "kernel::core", "kernel::error",
                "settings", "settings::api",
                "observability", "observability::api"
        })
package org.meanders.storage;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
