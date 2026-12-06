// REQ: REQ-13-020
// REQ: REQ-28-001
package org.meanders.security.api;

import org.meanders.kernel.error.Result;
import org.meanders.security.api.OwnerAuthModels.PasswordHash;

/** Owner strong password hashing and RFC 6238 TOTP authentication API. */
public interface OwnerAuthService {

    long NO_PRIOR_TOTP_STEP = Long.MIN_VALUE;

    Result<PasswordHash> hashPassword(RedactedSecret password);
    Result<Boolean> verifyPassword(
            RedactedSecret password, PasswordHash expected);
    Result<String> generateTotpCode(RedactedSecret secret, long step);
    Result<Long> verifyTotp(
            RedactedSecret secret, String code, long lastAcceptedStep);
    Result<Long> authenticateWithTotp(PasswordHash storedHash,
            RedactedSecret totpSecret, long lastTotpStep,
            RedactedSecret password, String totpCode);
}
