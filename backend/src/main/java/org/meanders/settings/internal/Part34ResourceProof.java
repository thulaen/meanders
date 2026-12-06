// REQ: REQ-27-002
// REQ: REQ-27-003
package org.meanders.settings.internal;

import java.math.BigDecimal;
import java.util.Map;
import java.util.Optional;
import org.meanders.kernel.error.DomainError;
import org.meanders.settings.api.ValidatedSettings;

/** Part 34 arithmetic memory budget and admission-ceiling proof checks. */
interface Part34ResourceProof {

    BigDecimal ALWAYS_ON_CORE_GB = new BigDecimal("9.05");
    BigDecimal DAY_WORKER_GB = new BigDecimal("1.30");
    BigDecimal STOPPED_IN_HEAVY_GB = new BigDecimal("0.90");
    BigDecimal ALWAYS_ON_DAY_GB = new BigDecimal("11.25");
    BigDecimal WEEKEND_BASE_GB = new BigDecimal("10.35");
    BigDecimal HEAVY_WORKER_OVERHEAD_GB = new BigDecimal("0.70");
    BigDecimal EXPANDED_HOST_GB = new BigDecimal("20.0");
    BigDecimal HUNDRED = new BigDecimal("100");

    static Optional<DomainError> verify(ValidatedSettings s) {
        BigDecimal cap = s.decimalValue("resources.cap_gb");
        BigDecimal headroom = s.decimalValue("resources.proof_headroom_gb");
        BigDecimal dayJob = s.decimalValue("resources.day_job_ceiling_gb");
        BigDecimal heavyJob = s.decimalValue("resources.heavy_job_ceiling_gb");
        BigDecimal stageJob =
                s.decimalValue("resources.test_stage_ceiling_gb");
        boolean expanded = cap.compareTo(EXPANDED_HOST_GB) >= 0;

        if (ALWAYS_ON_DAY_GB.add(dayJob).add(headroom).compareTo(cap) > 0) {
            return fail("Part 34 day budget L+J+H exceeds resources.cap_gb");
        }
        BigDecimal heavyFixed = ALWAYS_ON_CORE_GB.add(HEAVY_WORKER_OVERHEAD_GB)
                .add(expanded ? STOPPED_IN_HEAVY_GB : BigDecimal.ZERO);
        if (heavyFixed.add(heavyJob).add(headroom).compareTo(cap) > 0) {
            return fail("Part 34 heavy budget L+J+H exceeds resources.cap_gb");
        }
        BigDecimal stageBase = expanded ? ALWAYS_ON_DAY_GB : WEEKEND_BASE_GB;
        if (stageBase.add(stageJob).add(headroom).compareTo(cap) > 0) {
            return fail("Part 34 test-stage L+J+H exceeds resources.cap_gb");
        }
        int admPct = s.intValue("scheduler.admission_headroom_pct");
        BigDecimal admCeiling = cap.multiply(
                BigDecimal.valueOf(100L - admPct));
        BigDecimal minAdm = ALWAYS_ON_DAY_GB.multiply(HUNDRED);
        if (admCeiling.compareTo(minAdm) < 0) {
            return fail("Part 34 admission ceiling below always-on total");
        }
        return Optional.empty();
    }

    private static Optional<DomainError> fail(String msg) {
        return Optional.of(SettingErrors.validation(
                "SETTINGS.INVARIANT_VIOLATION", msg,
                Map.of("part", "34")));
    }
}
