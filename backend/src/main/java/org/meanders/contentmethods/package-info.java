// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "contentmethods",
        allowedDependencies = {
        "kernel",
        "settings",
        "observability",
        "nlp",
        "embedding",
        "knowledge",
        "retrieval",
        "xenforo",
        "policy"
        })
package org.meanders.contentmethods;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
