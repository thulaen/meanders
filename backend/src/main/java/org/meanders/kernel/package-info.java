// REQ: REQ-15-117
// REQ: REQ-25-001
// REQ: REQ-25-004
@NullMarked
@ApplicationModule(
        displayName = "kernel",
        type = ApplicationModule.Type.OPEN,
        allowedDependencies = {})
package org.meanders.kernel;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
