// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "xenforo",
        allowedDependencies = {
        "kernel",
        "settings",
        "security",
        "observability",
        "storage",
        "jobs"
        })
package org.meanders.xenforo;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
