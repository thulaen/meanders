// REQ: REQ-28-009
// REQ: REQ-15-010
// REQ: REQ-15-113
// REQ: REQ-15-116
// REQ: REQ-15-117
// REQ: REQ-15-118
// REQ: REQ-25-001
// REQ: REQ-25-004
// REQ: REQ-33-002
// REQ: REQ-15-122
// REQ: REQ-15-123
// REQ: REQ-15-124
// REQ: REQ-29-021
// REQ: REQ-29-023
// REQ: REQ-33-007
import com.github.spotbugs.snom.Confidence
import com.github.spotbugs.snom.Effort
import com.github.spotbugs.snom.SpotBugsTask
import net.ltgt.gradle.errorprone.errorprone
import net.ltgt.gradle.nullaway.nullaway
import org.gradle.jvm.toolchain.JvmVendorSpec
import org.springframework.boot.gradle.plugin.SpringBootPlugin

plugins {
    java
    checkstyle
    jacoco
    alias(libs.plugins.spring.boot)
    alias(libs.plugins.errorprone)
    alias(libs.plugins.nullaway)
    alias(libs.plugins.spotbugs)
    alias(libs.plugins.pitest)
}

group = "org.meanders"
version = "0.1.0-SNAPSHOT"

val tmpDir = System.getenv("TMPDIR")
    ?.takeIf { it.isNotBlank() && it != "/tmp" && !it.startsWith("/tmp/") }
    ?: System.getProperty("java.io.tmpdir")
        ?.takeIf { it.isNotBlank() && it != "/tmp" && !it.startsWith("/tmp/") }
    ?: "/srv/data/meanders/tmp"
val jqwikDbPath = layout.buildDirectory.file("jqwik-database")
    .get().asFile.absolutePath
val previewArgs =
    listOf("--enable-preview", "--add-modules=jdk.incubator.vector")
val runtimeJvmArgs = previewArgs + listOf(
    "-Djava.io.tmpdir=$tmpDir",
    "-Djqwik.database=$jqwikDbPath",
)

fun parsePackages(propName: String): List<String> =
    (findProperty(propName) as String?)
        ?.split(",")
        ?.map {
            it.trim().removeSuffix(".**").removeSuffix(".*").removeSuffix(".")
        }
        ?.filter { it.isNotEmpty() }
        ?: emptyList()

fun cgroupLimitBytes(): Long? {
    val f = file("/sys/fs/cgroup/memory.max")
    if (!f.isFile) return null
    val raw = runCatching { f.readText().trim() }.getOrNull() ?: return null
    return raw.toLongOrNull()
}

fun hostMemoryBytes(): Long? {
    val f = file("/proc/meminfo")
    if (!f.isFile) return null
    val line = runCatching {
        f.useLines { s ->
            s.firstOrNull { it.trimStart().startsWith("MemTotal:") }
        }
    }.getOrNull() ?: return null
    val m = Regex("""^\s*MemTotal:\s*(\d+)\s*([a-zA-Z]*)""").find(line)
        ?: return null
    val raw = m.groupValues[1].toLongOrNull() ?: return null
    return when (m.groupValues[2].lowercase()) {
        "kb" -> raw * 1024L
        "mb" -> raw * 1024L * 1024L
        "gb" -> raw * 1024L * 1024L * 1024L
        else -> raw
    }
}

val cgroupLim = cgroupLimitBytes()
val isHighMemHost = (hostMemoryBytes() ?: 0L) >= 32L * 1024 * 1024 * 1024

fun defaultConcurrencyCap(): Int {
    val constrained = System.getenv("MEANDERS_CI") == "1" ||
        (cgroupLim != null && cgroupLim < 4L * 1024 * 1024 * 1024)
    val cap = if (constrained) {
        if (cgroupLim != null && cgroupLim < 2L * 1024 * 1024 * 1024) 1 else 2
    } else if (isHighMemHost) 72 else 16
    return Runtime.getRuntime().availableProcessors().coerceAtMost(cap)
}

fun resolveBoundedIntProp(
    propName: String,
    maxVal: Int,
    defaultMax: Int = maxVal,
): Int =
    findProperty(propName)?.toString()?.trim()?.toIntOrNull()
        ?.coerceIn(1, maxVal)
        ?: defaultConcurrencyCap().coerceAtMost(defaultMax)

fun defaultJunitThreads(): Int = when {
    System.getenv("MEANDERS_CI") == "1" ||
        (cgroupLim != null && cgroupLim < 2L * 1024 * 1024 * 1024) -> 1
    cgroupLim != null && cgroupLim < 4L * 1024 * 1024 * 1024 -> 2
    isHighMemHost -> 8
    else -> 4
}

fun resolveHeapProp(propName: String, fallback: String): String {
    val raw = (findProperty(propName) as String?)?.trim() ?: return fallback
    return if (Regex("""^\d+[kmgKMG]$""").matches(raw)) raw else fallback
}

val targetPkgs = parsePackages("targetPackage")
val targetTestPkgs = parsePackages("targetTests").ifEmpty { targetPkgs }
val pitestThreads = resolveBoundedIntProp("pitestThreads", 72)
val junitThreads = findProperty("junitThreads")?.toString()?.trim()
    ?.toIntOrNull()?.coerceIn(1, 16)
    ?: defaultJunitThreads()
val lowMemCgroup = cgroupLim?.let { it < 2L * 1024 * 1024 * 1024 } ?: false
val pitestMaxHeap = resolveHeapProp(
    "pitestMaxHeap",
    if (lowMemCgroup) "384m" else "512m",
)
val testMaxHeap = resolveHeapProp("testMaxHeap", "384m")

java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(25))
        vendor.set(JvmVendorSpec.AMAZON)
    }
}

dependencies {
    implementation(platform(SpringBootPlugin.BOM_COORDINATES))
    implementation(platform(libs.spring.modulith.bom))
    implementation(libs.spring.boot.starter)
    implementation(libs.spring.modulith.starter.core)
    implementation(libs.jspecify)
    implementation(libs.micrometer.core)
    implementation(libs.opentelemetry.api)
    implementation(libs.openfeature.sdk)
    implementation(libs.guava)
    // REQ: REQ-04-069 (B1-09 storage core: jOOQ, Flyway, pgjdbc, Hikari)
    implementation(libs.jooq)
    implementation(libs.flyway.core)
    implementation(libs.postgresql)
    implementation(libs.spring.boot.starter.jdbc)
    compileOnly(
        "com.github.spotbugs:spotbugs-annotations:" +
            libs.versions.spotbugs.asProvider().get(),
    )
    testCompileOnly(
        "com.github.spotbugs:spotbugs-annotations:" +
            libs.versions.spotbugs.asProvider().get(),
    )

    errorprone(libs.errorprone.core)
    errorprone(libs.nullaway)
    spotbugsPlugins(libs.findsecbugs)

    testImplementation(platform(libs.testcontainers.bom))
    testImplementation(libs.spring.boot.starter.test)
    testImplementation(libs.spring.modulith.starter.test)
    testImplementation(libs.archunit.junit5)
    testImplementation(libs.jqwik)
    testImplementation(libs.guava.testlib)
    testImplementation(libs.assertj.core)
    testImplementation(libs.chaos.monkey.spring.boot)
    testImplementation(libs.spring.boot.starter.webmvc)
    testImplementation(libs.spring.boot.starter.restclient)
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

nullaway {
    onlyNullMarked.set(true)
    jspecifyMode.set(true)
}

tasks.withType<JavaCompile>().configureEach {
    options.encoding = "UTF-8"
    options.compilerArgs.addAll(
        previewArgs + listOf("-Xlint:all,-preview,-incubating", "-Werror"),
    )
    options.errorprone {
        allErrorsAsWarnings.set(false)
        nullaway {
            error()
        }
    }
}

tasks.withType<Test>().configureEach {
    useJUnitPlatform()
    maxParallelForks = resolveBoundedIntProp("testForks", 32, 16)
    maxHeapSize = testMaxHeap
    jvmArgs(runtimeJvmArgs)
    val p = "junit.jupiter.execution.parallel"
    mapOf(
        "java.io.tmpdir" to tmpDir,
        "jqwik.database" to jqwikDbPath,
        "$p.enabled" to "true",
        "$p.mode.default" to "concurrent",
        "$p.mode.classes.default" to "concurrent",
        "$p.config.strategy" to "fixed",
        "$p.config.fixed.parallelism" to junitThreads.toString(),
    ).forEach { (k, v) -> systemProperty(k, v) }
}

tasks.withType<JavaExec>().configureEach {
    jvmArgs(runtimeJvmArgs)
    systemProperty("java.io.tmpdir", tmpDir)
}

checkstyle {
    toolVersion = libs.versions.checkstyle.get()
    configFile = file("config/checkstyle/checkstyle.xml")
    isIgnoreFailures = false
    maxWarnings = 0
}

spotbugs {
    toolVersion.set(libs.versions.spotbugs.asProvider())
    effort.set(Effort.MAX)
    reportLevel.set(Confidence.LOW)
    ignoreFailures.set(false)
}

tasks.withType<SpotBugsTask>().configureEach {
    reports.create("xml") { required.set(true) }
    reports.create("html") { required.set(true) }
}

jacoco { toolVersion = libs.versions.jacoco.get() }

fun scopedClasses(): FileCollection {
    val out = sourceSets.main.get().output
    if (targetPkgs.isEmpty()) return out
    val includes = targetPkgs.map { "${it.replace('.', '/')}/**" }
    return out.asFileTree.matching { include(includes) }
}

tasks.jacocoTestReport {
    dependsOn(tasks.test)
    classDirectories.setFrom(scopedClasses())
    reports {
        xml.required.set(true)
        html.required.set(true)
    }
}

tasks.jacocoTestCoverageVerification {
    dependsOn(tasks.test)
    classDirectories.setFrom(scopedClasses())
    violationRules {
        rule {
            limit {
                counter = "LINE"
                value = "COVEREDRATIO"
                minimum = "1.0".toBigDecimal()
            }
            limit {
                counter = "BRANCH"
                value = "COVEREDRATIO"
                minimum = "1.0".toBigDecimal()
            }
        }
    }
}

pitest {
    pitestVersion.set(libs.versions.pitest.asProvider())
    junit5PluginVersion.set(libs.versions.pitest.junit5.get())
    excludedGroups.set(setOf("chaos"))
    targetClasses.set(
        if (targetPkgs.isEmpty()) setOf("org.meanders.*")
        else targetPkgs.map { "$it.*" }.toSet(),
    )
    targetTests.set(
        if (targetTestPkgs.isEmpty()) setOf("org.meanders.*")
        else targetTestPkgs.map { "$it.*" }.toSet(),
    )
    mutators.set(setOf("STRONGER"))
    outputFormats.set(setOf("XML", "HTML"))
    timestampedReports.set(false)
    mutationThreshold.set(90)
    coverageThreshold.set(100)
    threads.set(pitestThreads)
    mainProcessJvmArgs.set(listOf("-Xmx384m", "-Djava.io.tmpdir=$tmpDir"))
    jvmArgs.set(runtimeJvmArgs + listOf("-Xmx$pitestMaxHeap"))
}

val verifyVersionLocks = tasks.register("verifyVersionLocks") {
    group = "verification"
    description = "Verify libs.versions.toml matches Part 33 locked stack."
    doLast {
        val toml = file("gradle/libs.versions.toml").readLines()
        val dyn = Regex(
            """[+\[\]()*]|latest|SNAPSHOT""",
            RegexOption.IGNORE_CASE,
        )
        val entryRe = Regex("""^([a-z0-9-]+)\s*=\s*"([^"]+)"$""")
        val inlineVerRe = Regex("""version\s*=\s*"([^"]+)"""")
        val versions = mutableMapOf<String, String>()
        var section = ""
        for (raw in toml) {
            val line = raw.trim()
            if (line.startsWith("[")) {
                section = line
                continue
            }
            if (line.isEmpty() || line.startsWith("#")) continue
            if (section == "[versions]") {
                val m = entryRe.matchEntire(line)
                    ?: error("Malformed version entry: $line")
                val (k, v) = m.destructured
                if (dyn.containsMatchIn(v)) error("Dynamic version: $k=$v")
                versions[k] = v
            } else {
                val im = inlineVerRe.find(line)
                if (im != null && dyn.containsMatchIn(im.groupValues[1])) {
                    error("Dynamic inline version: $line")
                }
            }
        }
        mapOf(
            "java" to "25",
            "spring-boot" to "4.2.0",
            "guava" to "33.8.0-jre",
            "assertj" to "3.27.7",
            "chaos-monkey" to "4.0.0",
        ).forEach { (k, v) -> check(versions[k] == v) { "$k must be $v" } }
        check(versions["spring-modulith"]?.startsWith("2.") == true) {
            "spring-modulith must be 2.x"
        }
        check(versions["kafka"]?.startsWith("4.") == true) {
            "kafka must be 4.x"
        }
        val wrap = file("gradle/wrapper/gradle-wrapper.properties").readText()
        check(wrap.contains("gradle-9.")) {
            "gradle-wrapper.properties must pin Gradle 9.x"
        }
    }
}

val fuzz = sourceSets.create("fuzz") {
    compileClasspath += sourceSets.main.get().output +
        configurations.testCompileClasspath.get()
    runtimeClasspath += output + compileClasspath +
        configurations.testRuntimeClasspath.get()
}

val fuzzTest = tasks.register<Test>("fuzzTest") {
    description = "Runs fuzz regression harnesses under src/fuzz/java."
    group = "verification"
    testClassesDirs = fuzz.output.classesDirs
    classpath = fuzz.runtimeClasspath
}

tasks.test {
    useJUnitPlatform {
        excludeTags("chaos")
    }
    finalizedBy(tasks.jacocoTestReport)
}

val chaosTest = tasks.register<Test>("chaosTest") {
    description = "Runs @Tag(\"chaos\") Chaos Monkey resilience tests."
    group = "verification"
    testClassesDirs = sourceSets.test.get().output.classesDirs
    classpath = sourceSets.test.get().runtimeClasspath
    maxParallelForks = 1
    useJUnitPlatform {
        includeTags("chaos")
    }
    systemProperty("spring.profiles.active", "chaos-monkey")
    systemProperty("junit.jupiter.execution.parallel.enabled", "false")
    shouldRunAfter(tasks.test)
}

tasks.register("printInferCompileClasspath") {
    group = "verification"
    description = "Prints resolved main compileClasspath for Meta Infer."
    doLast {
        val cp = configurations.compileClasspath.get().asPath
        println("INFER_CLASSPATH=$cp")
    }
}

tasks.check {
    dependsOn(tasks.jacocoTestCoverageVerification, verifyVersionLocks,
        fuzzTest, chaosTest)
}
