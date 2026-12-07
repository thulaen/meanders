// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "bridge",
        allowedDependencies = {
        "kernel",
        "settings",
        "security",
        "observability",
        "policy",
        "ledger",
        "ranking",
        "xenforo"
        })
package org.meanders.bridge;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
