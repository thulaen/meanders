// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "retrieval",
        allowedDependencies = {
        "kernel",
        "settings",
        "observability",
        "jobs",
        "modelhub",
        "nlp",
        "embedding",
        "knowledge",
        "linkgraph",
        "xenforo"
        })
package org.meanders.retrieval;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
