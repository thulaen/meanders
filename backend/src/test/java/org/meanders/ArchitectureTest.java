// REQ: REQ-15-010
// REQ: REQ-15-116
// REQ: REQ-15-117
// REQ: REQ-15-122
// REQ: REQ-25-001
// REQ: REQ-25-004
// REQ: REQ-29-023
package org.meanders;

import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.classes;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.fields;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.methods;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;
import static org.assertj.core.api.Assertions.assertThat;

import com.tngtech.archunit.core.domain.JavaClasses;
import com.tngtech.archunit.core.importer.ClassFileImporter;
import com.tngtech.archunit.core.importer.ImportOption;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.Arrays;
import java.util.List;
import java.util.Random;
import java.util.Set;
import java.util.stream.Collectors;
import org.jspecify.annotations.NullMarked;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.modulith.ApplicationModule;
import org.springframework.modulith.core.ApplicationModules;

/** Verifies Spring Modulith boundaries and Part 25 architecture rules. */
class ArchitectureTest {

    private static final JavaClasses MAIN_CLASSES = new ClassFileImporter()
            .importPath(Path.of("build/classes/java/main"));

    private static final JavaClasses TEST_CLASSES = new ClassFileImporter()
            .withImportOption(ImportOption.Predefined.ONLY_INCLUDE_TESTS)
            .importPackages("org.meanders");

    @Test
    void allMainClassesResideInsideOrgMeandersBasePackage() {
        assertThat(MAIN_CLASSES).isNotEmpty();
        classes()
                .should().resideInAPackage("org.meanders..")
                .check(MAIN_CLASSES);
    }

    @Test
    void springModulithModulesVerifyAndMatchPart25Table() {
        ApplicationModules modules =
                ApplicationModules.of(MeandersApplication.class);
        modules.verify();
        assertThat(modules.stream().count()).isGreaterThan(0L);

        for (var mod : modules) {
            String name = mod.getIdentifier().toString();
            assertThat(Part25Topology.ALLOWED_DEPS).containsKey(name);
            var pkgInfo = mod.getBasePackage().getName() + ".package-info";
            var declared = MAIN_CLASSES.stream()
                    .filter(c -> c.getName().equals(pkgInfo))
                    .findFirst()
                    .orElseThrow();
            assertThat(declared.isAnnotatedWith(ApplicationModule.class))
                    .isTrue();
            ApplicationModule ann =
                    declared.getAnnotationOfType(ApplicationModule.class);
            Set<String> actual = Arrays.stream(ann.allowedDependencies())
                    .map(ArchitectureTest::moduleOf)
                    .collect(Collectors.toSet());
            assertThat(actual).isEqualTo(Part25Topology.ALLOWED_DEPS.get(name));
        }
    }

    private static String moduleOf(String dep) {
        int sep = dep.indexOf("::");
        return (sep < 0 ? dep : dep.substring(0, sep)).trim();
    }

    @Test
    void part25TopologyContainsAll25ModulesAndIsStrictlyAcyclic() {
        var deps = Part25Topology.ALLOWED_DEPS;
        assertThat(deps).hasSize(25);
        List<String> topo = Part25Topology.topologicalOrder(deps);
        assertThat(topo).hasSize(25);
        assertThat(deps.get("bridge")).contains("ranking");
        assertThat(deps.get("ranking")).doesNotContain("bridge", "meta");
        assertThat(deps.get("linkmethods")).doesNotContain("contentmethods");
        assertThat(deps.get("observability"))
                .containsExactlyInAnyOrder("kernel", "security");
    }

    @Test
    void everyModuleRespectsPart25AllowedDependencies() {
        for (var entry : Part25Topology.ALLOWED_DEPS.entrySet()) {
            String mod = entry.getKey();
            Set<String> allowed = entry.getValue();
            for (String other : Part25Topology.ALLOWED_DEPS.keySet()) {
                if (other.equals(mod)) {
                    continue;
                }
                String modPkg = "org.meanders." + mod + "..";
                if (!allowed.contains(other)) {
                    noClasses()
                            .that().resideInAPackage(modPkg)
                            .should().dependOnClassesThat()
                            .resideInAPackage("org.meanders." + other + "..")
                            .allowEmptyShould(true)
                            .check(MAIN_CLASSES);
                } else {
                    noClasses()
                            .that().resideInAPackage(modPkg)
                            .should().dependOnClassesThat()
                            .resideInAPackage(
                                    "org.meanders." + other + ".internal..")
                            .allowEmptyShould(true)
                            .check(MAIN_CLASSES);
                }
            }
        }
    }

    @Test
    void kernelRemainsPureWithNoSpringIoNetworkOrClock() {
        noClasses()
                .that().resideInAPackage("org.meanders.kernel..")
                .and().haveSimpleNameNotEndingWith("package-info")
                .should().dependOnClassesThat()
                .resideInAnyPackage(
                        "org.springframework..",
                        "java.io..",
                        "java.net..",
                        "java.nio.file..")
                .orShould().dependOnClassesThat()
                .belongToAnyOf(Clock.class, Random.class)
                .allowEmptyShould(true)
                .check(MAIN_CLASSES);
    }

    @Test
    void allMainPackagesDeclareNullMarked() {
        Set<String> pkgs = MAIN_CLASSES.stream()
                .map(c -> c.getPackageName())
                .collect(Collectors.toSet());
        assertThat(pkgs).isNotEmpty();
        for (String pkg : pkgs) {
            var pkgInfo = MAIN_CLASSES.stream()
                    .filter(c -> c.getName().equals(pkg + ".package-info"))
                    .findFirst();
            assertThat(pkgInfo)
                    .as("package-info.java required for %s", pkg)
                    .isPresent();
            assertThat(pkgInfo.get().isAnnotatedWith(NullMarked.class))
                    .as("@NullMarked required on %s", pkg)
                    .isTrue();
        }
    }

    @Test
    void wiringForbidsFieldAndSetterInjection() {
        fields().should().notBeAnnotatedWith(Autowired.class)
                .allowEmptyShould(true)
                .check(MAIN_CLASSES);
        methods().should().notBeAnnotatedWith(Autowired.class)
                .allowEmptyShould(true)
                .check(MAIN_CLASSES);
    }

    @Test
    void moduleCodeForbidsDirectClockAndUnseededRandomCalls() {
        noClasses()
                .that().resideOutsideOfPackage("org.meanders")
                .should().callMethod(Instant.class, "now")
                .orShould().callMethod(LocalDate.class, "now")
                .orShould().callMethod(LocalDateTime.class, "now")
                .orShould().callMethod(Clock.class, "systemUTC")
                .orShould().callMethod(Clock.class, "systemDefaultZone")
                .orShould().callMethod(System.class, "currentTimeMillis")
                .orShould().callMethod(Math.class, "random")
                .orShould().callConstructor(Random.class)
                .allowEmptyShould(true)
                .check(MAIN_CLASSES);
    }

    @Test
    void testsNeverUseEmbeddedFakeDatabasesOrMockFlyway() {
        noClasses()
                .should().dependOnClassesThat()
                .resideInAnyPackage(
                        "org.h2..",
                        "org.hsqldb..",
                        "org.apache.derby..",
                        "io.zonky.test.db.postgres..",
                        "com.opentable.db.postgres..")
                .allowEmptyShould(true)
                .check(TEST_CLASSES);
        fields()
                .that().haveRawType("org.flywaydb.core.Flyway")
                .or().haveRawType("javax.sql.DataSource")
                .should().notBeAnnotatedWith("org.mockito.Mock")
                .andShould().notBeAnnotatedWith(
                        "org.springframework.test.context.bean.override"
                                + ".mockito.MockitoBean")
                .allowEmptyShould(true)
                .check(TEST_CLASSES);
    }

    @Test
    void mainCodeNeverDependsOnChaosMonkeyLibrary() {
        noClasses()
                .should().dependOnClassesThat()
                .resideInAnyPackage(
                        "de.codecentric.chaos..",
                        "de.codecentric.spring.boot.chaos..")
                .allowEmptyShould(true)
                .check(MAIN_CLASSES);
    }
}
