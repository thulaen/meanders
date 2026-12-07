// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "searchmodel",
        allowedDependencies = {
        "kernel",
        "settings",
        "observability",
        "jobs",
        "google",
        "xenforo",
        "nlp",
        "knowledge",
        "linkgraph",
        "retrieval",
        "policy"
        })
package org.meanders.searchmodel;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
