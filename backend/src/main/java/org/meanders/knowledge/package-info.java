// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "knowledge",
        allowedDependencies = {
        "kernel",
        "settings",
        "observability",
        "jobs",
        "nlp",
        "embedding",
        "xenforo"
        })
package org.meanders.knowledge;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
