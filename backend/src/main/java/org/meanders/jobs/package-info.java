// REQ: REQ-25-001
@NullMarked
@ApplicationModule(
        displayName = "jobs",
        allowedDependencies = {
                "kernel", "kernel::core", "kernel::error",
                "settings", "settings::api",
                "security", "security::api",
                "observability", "observability::api",
                "storage", "storage::api"
        })
package org.meanders.jobs;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
