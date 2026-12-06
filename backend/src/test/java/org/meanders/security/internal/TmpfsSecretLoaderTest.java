// REQ: REQ-13-006
// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.PosixFilePermissions;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.security.api.SecretStore;

/** Fail-closed tests for TmpfsSecretLoader (0700/0600, symlinks, SOPS/age). */
class TmpfsSecretLoaderTest {

    private final TmpfsSecretLoader loader = new TmpfsSecretLoader();

    @Test
    void loadsValidSecretsAndBlocklistFrom0700And0500Dirs(@TempDir Path tmp)
            throws IOException {
        Path dir = secureDir(tmp.resolve("secrets"), "rwx------");
        writeSecret(dir.resolve("kek-v1"), "super-secret-kek-value",
                "rw-------");
        writeSecret(dir.resolve("ro-token"), "readonly-token", "r--------");
        Path blFile = dir.resolve("privacy-blocklist");
        Files.write(blFile, java.util.List.of(
                "# ADR-0019 comment", "\u3000\u2003",
                "  private-site.example  ", "hidden-topic"));
        setPerms(blFile, "rw-------");

        Result<SecretStore> res = loader.loadWithBlocklist(
                dir, Set.of("kek-v1", "ro-token"), "privacy-blocklist");
        assertThat(res.isOk()).isTrue();
        SecretStore store = res.orElseThrow();
        assertThat(store.require("kek-v1").orElseThrow().asUtf8())
                .isEqualTo("super-secret-kek-value");
        assertThat(store.require("ro-token").orElseThrow().asUtf8())
                .isEqualTo("readonly-token");
        assertThat(store.privacyBlocklist())
                .containsExactlyInAnyOrder(
                        "private-site.example", "hidden-topic");

        setPerms(dir, "r-x------");
        try {
            Result<SecretStore> roDir = loader.load(dir, Set.of("kek-v1"));
            assertThat(roDir.isOk()).isTrue();
            assertThat(roDir.orElseThrow().privacyBlocklist()).isEmpty();
        } finally {
            setPerms(dir, "rwx------");
        }
    }

    @Test
    void rejectsMissingNonDirSymlinkAndPermissiveDirectories(@TempDir Path tmp)
            throws IOException {
        assertErr(loader.load(tmp.resolve("does-not-exist"), Set.of("a")),
                DomainError.AuthFailed.class, "security.secret.dir_invalid");

        Path regular = Files.writeString(tmp.resolve("not-a-dir"), "x");
        assertErr(loader.load(regular, Set.of("a")),
                DomainError.AuthFailed.class, "security.secret.dir_invalid");

        Path realDir = secureDir(tmp.resolve("real-dir"), "rwx------");
        Path linkDir = Files.createSymbolicLink(
                tmp.resolve("link-dir"), realDir);
        assertErr(loader.load(linkDir, Set.of("a")),
                DomainError.PolicyDenied.class,
                "security.secret.symlink_rejected");

        Path openDir = tmp.resolve("open-dir");
        Files.createDirectory(openDir);
        setPerms(openDir, "rwxr-xr-x");
        assertErr(loader.load(openDir, Set.of("a")),
                DomainError.PolicyDenied.class,
                "security.secret.unsafe_permissions");
    }

    @Test
    void rejectsInvalidNamesSymlinksMissingFilesAndBadPermissions(
            @TempDir Path tmp) throws IOException {
        Path dir = secureDir(tmp.resolve("sec"), "rwx------");
        assertErr(loader.load(dir, Set.of("../escape")),
                DomainError.Validation.class, "security.secret.invalid_name");
        assertErr(loader.load(dir, Set.of("absent")),
                DomainError.AuthFailed.class, "security.secret.missing");

        Path target = writeSecret(tmp.resolve("outside"), "val", "rw-------");
        Files.createSymbolicLink(dir.resolve("sym-secret"), target);
        assertErr(loader.load(dir, Set.of("sym-secret")),
                DomainError.PolicyDenied.class,
                "security.secret.symlink_rejected");

        secureDir(dir.resolve("nested-dir"), "rwx------");
        assertErr(loader.load(dir, Set.of("nested-dir")),
                DomainError.AuthFailed.class, "security.secret.missing");

        writeSecret(dir.resolve("world-read"), "CANARY_LEAK_777", "rw-r--r--");
        Result<SecretStore> worldRes = loader.load(dir, Set.of("world-read"));
        assertErr(worldRes, DomainError.PolicyDenied.class,
                "security.secret.unsafe_permissions");
        assertThat(worldRes.errorOption().orElseThrow().toString())
                .doesNotContain("CANARY_LEAK_777");

        writeSecret(dir.resolve("exec-file"), "val", "rwx------");
        assertErr(loader.load(dir, Set.of("exec-file")),
                DomainError.PolicyDenied.class,
                "security.secret.unsafe_permissions");
    }

    @Test
    void rejectsEmptyOversizedAndPostReadSizeViolations(@TempDir Path tmp)
            throws IOException {
        Path dir = secureDir(tmp.resolve("sec"), "rwx------");
        writeSecret(dir.resolve("empty"), "", "rw-------");
        assertErr(loader.load(dir, Set.of("empty")),
                DomainError.Validation.class, "security.secret.invalid_size");

        byte[] exactMax = new byte[TmpfsSecretLoader.MAX_SECRET_BYTES];
        java.util.Arrays.fill(exactMax, (byte) 'A');
        Path maxFile = dir.resolve("exact-max");
        Files.write(maxFile, exactMax);
        setPerms(maxFile, "rw-------");
        assertThat(loader.load(dir, Set.of("exact-max")).isOk()).isTrue();

        byte[] tooBig = new byte[TmpfsSecretLoader.MAX_SECRET_BYTES + 1];
        java.util.Arrays.fill(tooBig, (byte) 'B');
        Path bigFile = dir.resolve("too-big");
        Files.write(bigFile, tooBig);
        setPerms(bigFile, "rw-------");
        assertErr(loader.load(dir, Set.of("too-big")),
                DomainError.Validation.class, "security.secret.invalid_size");

        TmpfsSecretLoader grew = TmpfsSecretLoader.withReader(f -> tooBig);
        assertErr(grew.load(dir, Set.of("exact-max")),
                DomainError.Validation.class, "security.secret.invalid_size");

        TmpfsSecretLoader shrunk =
                TmpfsSecretLoader.withReader(f -> new byte[0]);
        assertErr(shrunk.load(dir, Set.of("exact-max")),
                DomainError.Validation.class, "security.secret.invalid_size");
    }

    @Test
    void rejectsWhitespaceAndUndecryptedSopsOrAgeFiles(@TempDir Path tmp)
            throws IOException {
        Path dir = secureDir(tmp.resolve("sec"), "rwx------");
        writeSecret(dir.resolve("blank"), "  \t\r\n ", "rw-------");
        assertErr(loader.load(dir, Set.of("blank")),
                DomainError.Validation.class, "security.secret.empty");

        writeSecret(dir.resolve("sops-exact"), "ENC[AES256_GCM,", "rw-------");
        assertErr(loader.load(dir, Set.of("sops-exact")),
                DomainError.AuthFailed.class, "security.secret.corrupted");

        writeSecret(dir.resolve("sops-raw"),
                "api_key: ENC[AES256_GCM,data:CANARY_CIPHER,tag:abc]",
                "rw-------");
        Result<SecretStore> sopsRes = loader.load(dir, Set.of("sops-raw"));
        assertErr(sopsRes, DomainError.AuthFailed.class,
                "security.secret.corrupted");
        assertThat(sopsRes.errorOption().orElseThrow().toString())
                .doesNotContain("CANARY_CIPHER");

        writeSecret(dir.resolve("age-bin"),
                "age-encryption.org/v1\n-> X25519 abc\n", "rw-------");
        assertErr(loader.load(dir, Set.of("age-bin")),
                DomainError.AuthFailed.class, "security.secret.corrupted");

        writeSecret(dir.resolve("age-armor"),
                "-----BEGIN AGE ENCRYPTED FILE-----\nYWdl\n", "rw-------");
        assertErr(loader.load(dir, Set.of("age-armor")),
                DomainError.AuthFailed.class, "security.secret.corrupted");
    }

    @Test
    void rejectsBadBlocklistZeroizesBuffersAndHidesIoDetails(@TempDir Path tmp)
            throws IOException {
        Path dir = secureDir(tmp.resolve("sec"), "rwx------");
        writeSecret(dir.resolve("tok"), "valid-token", "rw-------");
        writeSecret(dir.resolve("bl-comments"), "# only comment\n\u3000\n",
                "rw-------");
        assertErr(loader.loadWithBlocklist(dir, Set.of("tok"), "bl-comments"),
                DomainError.Validation.class, "security.secret.empty");

        Path badUtf8 = dir.resolve("bl-bad");
        Files.write(badUtf8,
                new byte[] {(byte) 0xFF, (byte) 0xFE, (byte) 0xFD});
        setPerms(badUtf8, "rw-------");
        assertErr(loader.loadWithBlocklist(dir, Set.of("tok"), "bl-bad"),
                DomainError.AuthFailed.class, "security.secret.corrupted");
        assertErr(loader.loadWithBlocklist(dir, Set.of("tok"), "bl-missing"),
                DomainError.AuthFailed.class, "security.secret.missing");

        byte[] okBuf = "zeroize-ok".getBytes(StandardCharsets.UTF_8);
        assertThat(TmpfsSecretLoader.withReader(f -> okBuf)
                .load(dir, Set.of("tok")).isOk()).isTrue();
        assertThat(okBuf).containsOnly((byte) 0);

        byte[] errBuf = "ENC[AES256_GCM,x".getBytes(StandardCharsets.UTF_8);
        assertErr(TmpfsSecretLoader.withReader(f -> errBuf)
                .load(dir, Set.of("tok")),
                DomainError.AuthFailed.class, "security.secret.corrupted");
        assertThat(errBuf).containsOnly((byte) 0);

        TmpfsSecretLoader failing = TmpfsSecretLoader.withReader(file -> {
            throw new IOException("CANARY_IO_DETAIL_SECRET");
        });
        Result<SecretStore> ioErr = failing.load(dir, Set.of("tok"));
        assertErr(ioErr, DomainError.AuthFailed.class,
                "security.secret.read_failed");
        assertThat(ioErr.errorOption().orElseThrow().toString())
                .doesNotContain("CANARY_IO_DETAIL_SECRET");
    }

    private static Path secureDir(Path dir, String perms) throws IOException {
        Files.createDirectory(dir);
        setPerms(dir, perms);
        return dir;
    }

    private static Path writeSecret(Path file, String content, String perms)
            throws IOException {
        Files.writeString(file, content, StandardCharsets.UTF_8);
        setPerms(file, perms);
        return file;
    }

    private static void setPerms(Path path, String perms) throws IOException {
        Files.setPosixFilePermissions(
                path, PosixFilePermissions.fromString(perms));
    }

    private static void assertErr(Result<?> res,
            Class<? extends DomainError> type, String code) {
        assertThat(res.isErr()).isTrue();
        DomainError err = res.errorOption().orElseThrow();
        assertThat(err).isInstanceOf(type);
        assertThat(err.eventCode().value()).isEqualTo(code);
    }
}
