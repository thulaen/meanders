// REQ: REQ-23-078
// REQ: REQ-26-009
// REQ: REQ-29-006
// REQ: REQ-30-008
// REQ: REQ-30-010
@NullMarked
@ApplicationModule(
        displayName = "operations",
        allowedDependencies = {
                "kernel", "kernel::error", "settings", "settings::api",
                "security", "security::api", "observability",
                "storage", "storage::api", "jobs", "modelhub",
                "xenforo", "embedding", "knowledge", "retrieval",
                "ranking", "bridge"
        })
package org.meanders.operations;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
