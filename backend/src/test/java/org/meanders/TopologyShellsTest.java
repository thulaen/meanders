// REQ: REQ-25-001
package org.meanders;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.HashSet;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.springframework.modulith.core.ApplicationModules;

/** Proves every built module shell is discovered. */
class TopologyShellsTest {

    @Test
    void allBuiltTableModulesAreDiscovered() {
        ApplicationModules modules = ApplicationModules
                .of(MeandersApplication.class);
        Set<String> names = new HashSet<>();
        modules.forEach(module -> names
                .add(module.getIdentifier().toString()));
        assertThat(names).containsExactlyInAnyOrder(
                "kernel", "security", "observability",
                "settings", "storage", "jobs",
                "operations", "modelhub", "xenforo",
                "google", "nlp", "embedding",
                "knowledge", "linkgraph", "retrieval",
                "searchmodel", "policy",
                "contentmethods", "linkmethods",
                "ranking", "ledger", "bridge");
        modules.verify();
    }
}
