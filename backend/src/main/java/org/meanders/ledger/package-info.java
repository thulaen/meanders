// REQ: REQ-25-001
/** Shell owned by a later build stage; no behavior yet. */
@NullMarked
@ApplicationModule(
        displayName = "ledger",
        allowedDependencies = {
        "kernel",
        "settings",
        "security",
        "observability",
        "policy",
        "contentmethods",
        "retrieval",
        "knowledge",
        "ranking",
        "xenforo",
        "google"
        })
package org.meanders.ledger;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
