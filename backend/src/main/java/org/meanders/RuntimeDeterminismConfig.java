// REQ: REQ-25-013
package org.meanders;

import java.time.Clock;
import org.springframework.boot.autoconfigure.condition.*;
import org.springframework.context.annotation.*;

/** Root application configuration providing UTC Clock and seeded RNG. */
@Configuration(proxyBeanMethods = false)
public class RuntimeDeterminismConfig {
    @Bean @ConditionalOnMissingBean
    Clock systemClock() { return Clock.systemUTC(); }
    @Bean @ConditionalOnMissingBean
    SeededRandomFactory seededRandomFactory() {
        return SeededRandomFactory.splittable();
    }
}
