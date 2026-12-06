// REQ: REQ-28-009
@NullMarked
@ApplicationModule(
        displayName = "observability",
        allowedDependencies = {
                "kernel", "kernel::core", "kernel::error", "security::api"
        })
package org.meanders.observability;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
