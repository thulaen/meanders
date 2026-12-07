// REQ: REQ-33-002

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
