// REQ: REQ-29-002
// REQ: REQ-29-007
// REQ: REQ-29-020
package org.meanders.bdd;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.PosixFilePermissions;
import java.sql.Connection;
import java.sql.ResultSet;
import java.sql.Statement;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import javax.sql.DataSource;
import org.meanders.operations.startup.api.StartupRequest;
import org.meanders.operations.startup.internal.StartupGate;
import org.meanders.security.api.SecretLoaders;
import org.meanders.settings.api.SettingRegistries;
import org.meanders.settings.api.SettingValue;
import org.meanders.storage.internal.FlywayLocations;
import org.postgresql.ds.PGSimpleDataSource;
import org.testcontainers.postgresql.PostgreSQLContainer;

/**
 * Shared hermetic fixtures for the Slice 1 BDD scenarios:
 * container-backed datasources, tmpfs secrets, and gate
 * requests. No behavior lives here, only fixture assembly.
 */
final class Slice1Harness {

    private Slice1Harness() {
    }

    static DataSource dataSource(PostgreSQLContainer container,
            String database) {
        PGSimpleDataSource ds = new PGSimpleDataSource();
        ds.setServerNames(
                new String[] {container.getHost()});
        ds.setPortNumbers(new int[] {
                container.getMappedPort(5432)});
        ds.setDatabaseName(database);
        ds.setUser(container.getUsername());
        ds.setPassword(container.getPassword());
        return ds;
    }

    static DataSource freshDb(PostgreSQLContainer container,
            String name) throws Exception {
        try (Connection admin = dataSource(container,
                container.getDatabaseName()).getConnection();
                Statement stmt = admin.createStatement()) {
            stmt.execute("CREATE DATABASE \"" + name + "\"");
        }
        return dataSource(container, name);
    }

    static long moduleTableCount(DataSource ds)
            throws Exception {
        try (Connection conn = ds.getConnection();
                Statement stmt = conn.createStatement();
                ResultSet rows = stmt.executeQuery(
                        "SELECT count(*) FROM information_schema"
                                + ".tables WHERE table_schema IN "
                                + "('settings','observability',"
                                + "'outbox','jobs','operations')")) {
            rows.next();
            return rows.getLong(1);
        }
    }

    static Path secretDir(Path root, String name,
            String secret) throws Exception {
        Path dir = root.resolve(name);
        Files.createDirectory(dir,
                PosixFilePermissions.asFileAttribute(
                        PosixFilePermissions.fromString(
                                "rwx------")));
        Path file = dir.resolve("pg_password");
        Files.write(file,
                secret.getBytes(StandardCharsets.UTF_8));
        Files.setPosixFilePermissions(file,
                PosixFilePermissions.fromString("rw-------"));
        return dir;
    }

    static StartupRequest request(
            Map<String, SettingValue> env, Path secretDir,
            Set<String> required, DataSource dataSource) {
        var registry = SettingRegistries.defaults();
        return new StartupRequest(registry,
                SettingRegistries.validator(registry),
                SecretLoaders.tmpfs(), env, Map.of(),
                Map.of(), moduleLocations(), secretDir,
                required, dataSource);
    }

    static void migrateDefault(
            PostgreSQLContainer container) {
        DataSource ds = dataSource(container,
                container.getDatabaseName());
        var res = StartupGate.start(request(Map.of(),
                Path.of("unused"), Set.of(), ds));
        if (res.isErr()) {
            throw new IllegalStateException(
                    "migrate failed: " + res.errorOption()
                            .orElseThrow());
        }
    }

    static Map<String, String> moduleLocations() {
        // LinkedHashMap keeps layer order; Map.copyOf would not
        // guarantee it.
        Map<String, String> out = new LinkedHashMap<>();
        for (String module : FlywayLocations.MODULES) {
            out.put(module, FlywayLocations.forModule(module));
        }
        return out;
    }
}
