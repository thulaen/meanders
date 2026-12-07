// REQ: REQ-25-010
package org.meanders.storage.outbox.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;
import org.meanders.storage.outbox.api.Externalized;

/** Unit tests for the @Externalized event registry. */
class ExternalizedRegistryTest {

    @Externalized
    static final class ThreadPublished {
    }

    static final class PlainListener {
    }

    @Test
    void registersAnnotatedType() {
        ExternalizedRegistry registry =
                new ExternalizedRegistry();
        registry.register(ThreadPublished.class, 1);
        ExternalizedRegistry.Entry entry =
                registry.resolve("ThreadPublished");
        assertThat(entry.eventType())
                .isEqualTo("ThreadPublished");
        assertThat(entry.schemaVersion()).isEqualTo(1);
        assertThat(entry.schemaLocation()).isEqualTo(
                "contracts/events/ThreadPublished.v1.json");
    }

    @Test
    void buildsSchemaLocations() {
        assertThat(ExternalizedRegistry.locationFor(
                "ThreadPublished", 2)).isEqualTo(
                        "contracts/events/"
                                + "ThreadPublished.v2.json");
        assertThatThrownBy(() ->
                ExternalizedRegistry.locationFor(" ", 1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() ->
                ExternalizedRegistry.locationFor(
                        "ThreadPublished", -1))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsNonAnnotatedType() {
        ExternalizedRegistry registry =
                new ExternalizedRegistry();
        assertThatThrownBy(() ->
                registry.register(PlainListener.class, 1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() ->
                registry.register(ThreadPublished.class, -1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> registry.resolve("ThreadPublished"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void acceptsZeroSchemaVersion() {
        ExternalizedRegistry registry =
                new ExternalizedRegistry();
        registry.register(ThreadPublished.class, 0);
        assertThat(registry
                .resolve("ThreadPublished")
                .schemaVersion()).isZero();
        assertThat(ExternalizedRegistry.locationFor(
                "ThreadPublished", 0)).isEqualTo(
                        "contracts/events/"
                                + "ThreadPublished.v0.json");
    }

    @Test
    void rejectsBlankAndUnknownTypes() {
        ExternalizedRegistry registry =
                new ExternalizedRegistry();
        registry.register(ThreadPublished.class, 1);
        assertThatThrownBy(() -> registry.resolve(" "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> registry.resolve(""))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> registry.resolve("NoSuchEvent"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsBadEntries() {
        assertThatThrownBy(() ->
                new ExternalizedRegistry.Entry(
                        "", 1, "contracts/events/x.v1.json"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() ->
                new ExternalizedRegistry.Entry(
                        "ThreadPublished", -1,
                        "contracts/events/x.v1.json"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() ->
                new ExternalizedRegistry.Entry(
                        "ThreadPublished", 1, " "))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
