// REQ: REQ-28-009
// REQ: REQ-15-010
// REQ: REQ-15-113
// REQ: REQ-15-116
// REQ: REQ-15-117
// REQ: REQ-15-118
// REQ: REQ-25-001
// REQ: REQ-25-004
// REQ: REQ-33-002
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
val previewArgs = listOf(
    "--enable-preview",
    "--add-modules=jdk.incubator.vector",
)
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

fun defaultConcurrencyCap(): Int {
    val lim = cgroupLimitBytes()
    val constrained = System.getenv("MEANDERS_CI") == "1" ||
        (lim != null && lim < 4L * 1024 * 1024 * 1024)
    val cap = if (constrained) {
        if (lim != null && lim < 2L * 1024 * 1024 * 1024) 1 else 2
    } else {
        16
    }
    return Runtime.getRuntime().availableProcessors().coerceAtMost(cap)
}

fun resolveBoundedIntProp(propName: String, maxVal: Int): Int =
    (findProperty(propName) as String?)
        ?.toIntOrNull()
        ?.coerceIn(1, maxVal)
        ?: defaultConcurrencyCap().coerceAtMost(maxVal)

fun resolveHeapProp(propName: String, fallback: String): String {
    val raw = (findProperty(propName) as String?)?.trim() ?: return fallback
    return if (Regex("""^\d+[kmgKMG]$""").matches(raw)) raw else fallback
}

val targetPkgs = parsePackages("targetPackage")
val targetTestPkgs = parsePackages("targetTests").ifEmpty { targetPkgs }
val pitestThreads = resolveBoundedIntProp("pitestThreads", 16)
val pitestMaxHeap = resolveHeapProp("pitestMaxHeap", "256m")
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
    maxParallelForks = resolveBoundedIntProp("testForks", 16)
    maxHeapSize = testMaxHeap
    jvmArgs(runtimeJvmArgs)
    systemProperty("java.io.tmpdir", tmpDir)
    systemProperty("jqwik.database", jqwikDbPath)
    finalizedBy(tasks.jacocoTestReport)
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

jacoco {
    toolVersion = libs.versions.jacoco.get()
}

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
        check(versions["java"] == "25") { "java must be 25" }
        check(versions["spring-boot"] == "4.2.0") {
            "spring-boot must be 4.2.0"
        }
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

tasks.check {
    dependsOn(
        tasks.jacocoTestCoverageVerification,
        verifyVersionLocks,
        fuzzTest,
    )
}
