// REQ: REQ-25-001
// REQ: REQ-33-002
pluginManagement {
    repositories {
        gradlePluginPortal()
        mavenCentral()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        mavenCentral()
    }
}

rootProject.name = "meanders-backend"

buildCache {
    local {
        isEnabled = true
        isPush = true
        directory = File(gradle.gradleUserHomeDir, "caches/build-cache-1")
    }
}
