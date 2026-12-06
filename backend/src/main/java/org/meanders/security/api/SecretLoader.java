// REQ: REQ-13-006
// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.api;

import java.nio.file.Path;
import java.util.Set;
import org.meanders.kernel.error.Result;

/** Fail-closed loader for SOPS/age decrypted runtime tmpfs secrets. */
public interface SecretLoader {

    Result<SecretStore> load(Path secretDir, Set<String> required);

    Result<SecretStore> loadWithBlocklist(
            Path secretDir, Set<String> required, String blocklistName);
}
