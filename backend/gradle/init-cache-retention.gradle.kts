// REQ: REQ-15-118
// REQ: REQ-33-002
import org.gradle.api.cache.Cleanup

val retentionDays = (
    gradle.startParameter.projectProperties["cacheRetentionDays"]
        ?: System.getProperty("meanders.cacheRetentionDays")
    )?.toIntOrNull()?.coerceIn(1, 365) ?: 7

beforeSettings {
    caches {
        cleanup.set(Cleanup.DEFAULT)
        buildCache { setRemoveUnusedEntriesAfterDays(retentionDays) }
        createdResources { setRemoveUnusedEntriesAfterDays(retentionDays) }
        downloadedResources { setRemoveUnusedEntriesAfterDays(retentionDays) }
        releasedWrappers { setRemoveUnusedEntriesAfterDays(retentionDays) }
        snapshotWrappers { setRemoveUnusedEntriesAfterDays(retentionDays) }
        daemonLogs { setRemoveUnusedEntriesAfterDays(retentionDays) }
    }
}
