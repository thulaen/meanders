// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "nlp",
        allowedDependencies = {
        "kernel",
        "settings",
        "observability",
        "jobs",
        "modelhub",
        "xenforo"
        })
package org.meanders.nlp;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
