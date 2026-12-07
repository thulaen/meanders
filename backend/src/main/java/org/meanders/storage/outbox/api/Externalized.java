// REQ: REQ-25-010
package org.meanders.storage.outbox.api;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Marks an event record as relayed to Kafka. Only
 * annotated types may register in ExternalizedRegistry
 * and each needs a schema in contracts/events/.
 */
@Retention(RetentionPolicy.RUNTIME)
@Target(ElementType.TYPE)
public @interface Externalized {
}
