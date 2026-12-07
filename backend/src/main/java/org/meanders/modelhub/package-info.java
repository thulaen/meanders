// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "modelhub",
        allowedDependencies = {
        "kernel",
        "settings",
        "observability",
        "storage",
        "jobs"
        })
package org.meanders.modelhub;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
