// REQ: REQ-27-002
// REQ: REQ-27-003
package org.meanders.settings.api;

import java.util.Map;
import org.meanders.kernel.error.Result;

/** Fail-fast Part 27 range and cross-field invariant validator SPI. */
public interface SettingsValidator {

    Result<ValidatedSettings> validateAll(Map<String, SettingValue> values);

    Result<ValidatedSettings> validateOverrides(
            Map<String, SettingValue> base,
            Map<String, SettingValue> overrides);
}
