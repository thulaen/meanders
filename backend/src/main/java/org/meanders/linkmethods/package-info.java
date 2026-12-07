// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "linkmethods",
        allowedDependencies = {
        "kernel",
        "settings",
        "observability",
        "nlp",
        "embedding",
        "knowledge",
        "linkgraph",
        "retrieval",
        "xenforo",
        "policy"
        })
package org.meanders.linkmethods;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
