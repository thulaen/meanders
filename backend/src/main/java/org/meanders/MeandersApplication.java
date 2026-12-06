// REQ: REQ-25-001
// REQ: REQ-25-004
package org.meanders;

import java.util.Objects;
import java.util.function.BiFunction;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.ConfigurableApplicationContext;

/** Canonical Spring Boot modular monolith entry point (Part 25). */
@SpringBootApplication
public class MeandersApplication {

    public static void main(String[] args) {
        start(args, SpringApplication::run);
    }

    static ConfigurableApplicationContext start(
            String[] args,
            BiFunction<Class<?>, String[], ConfigurableApplicationContext>
                    launcher) {
        Objects.requireNonNull(args, "args must not be null");
        Objects.requireNonNull(launcher, "launcher must not be null");
        return launcher.apply(MeandersApplication.class, args);
    }
}
