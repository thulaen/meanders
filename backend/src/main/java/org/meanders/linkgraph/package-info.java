// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "linkgraph",
        allowedDependencies = {
        "kernel",
        "settings",
        "observability",
        "jobs",
        "xenforo",
        "knowledge"
        })
package org.meanders.linkgraph;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
