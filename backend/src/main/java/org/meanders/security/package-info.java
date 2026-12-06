// REQ: REQ-13-006
// REQ: REQ-13-008
// REQ: REQ-28-001
@NullMarked
@ApplicationModule(
        displayName = "security",
        allowedDependencies = {"kernel", "kernel::error"})
package org.meanders.security;

import org.jspecify.annotations.NullMarked;
import org.springframework.modulith.ApplicationModule;
