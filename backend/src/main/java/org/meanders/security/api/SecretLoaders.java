// REQ: REQ-29-002
// REQ: REQ-29-007
package org.meanders.security.api;

import org.meanders.security.internal.TmpfsSecretLoader;

/**
 * Public entry point for the tmpfs secret loader. Modules
 * outside security must not touch the internal loader.
 */
public final class SecretLoaders {

    private SecretLoaders() {
    }

    /** The fail-closed tmpfs secret loader. */
    public static SecretLoader tmpfs() {
        return new TmpfsSecretLoader();
    }
}
