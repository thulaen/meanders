// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "policy",
        allowedDependencies = {
        "kernel",
        "security",
        "settings",
        "observability"
        })
package org.meanders.policy;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
