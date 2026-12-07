// REQ: REQ-32-004
package org.meanders.jobs.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;

/** Validation tests for the stable Temporal job payload. */
class JobPayloadTest {

    @Test
    void acceptsLogicalNameAndSchemaVersion() {
        JobPayload payload = new JobPayload(
                "crawl-page", 1, "{\"page\":2}");
        assertThat(payload.logicalName())
                .isEqualTo("crawl-page");
        assertThat(payload.schemaVersion()).isEqualTo(1);
        assertThat(payload.json()).isEqualTo("{\"page\":2}");
    }

    @Test
    void acceptsZeroSchemaVersionForFirstPayloads() {
        JobPayload payload =
                new JobPayload("embed-batch", 0, "[]");
        assertThat(payload.schemaVersion()).isZero();
    }

    @Test
    void rejectsBlankNameNegativeVersionBlankJson() {
        assertThatThrownBy(
                () -> new JobPayload("  ", 1, "{}"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new JobPayload("crawl-page", -1, "{}"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new JobPayload(
                        "crawl-page", 1, "   "))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
