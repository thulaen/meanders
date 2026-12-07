// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "embedding",
        allowedDependencies = {
        "kernel",
        "settings",
        "observability",
        "jobs",
        "modelhub",
        "nlp",
        "xenforo"
        })
package org.meanders.embedding;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
