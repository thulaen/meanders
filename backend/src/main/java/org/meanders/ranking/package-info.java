// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "ranking",
        allowedDependencies = {
        "kernel",
        "settings",
        "observability",
        "jobs",
        "modelhub",
        "retrieval",
        "knowledge",
        "searchmodel",
        "contentmethods",
        "linkmethods",
        "policy"
        })
package org.meanders.ranking;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
