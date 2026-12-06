// REQ: REQ-13-006
// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.internal;

import static java.nio.file.attribute.PosixFilePermission.OWNER_EXECUTE;
import static java.nio.file.attribute.PosixFilePermission.OWNER_READ;
import static java.nio.file.attribute.PosixFilePermission.OWNER_WRITE;

import java.io.*;
import java.nio.ByteBuffer;
import java.nio.charset.*;
import java.nio.file.*;
import java.nio.file.attribute.*;
import java.util.*;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.error.*;
import org.meanders.security.api.*;
import org.springframework.stereotype.Component;

/** Fail-closed SOPS/age tmpfs secret loader enforcing 0700/0600 permissions. */
@Component
public final class TmpfsSecretLoader implements SecretLoader {

    public static final int MAX_SECRET_BYTES = 65_536;
    private static final List<byte[]> CIPHER_MARKERS = List.of(
            ascii("ENC[AES256_GCM,"), ascii("age-encryption.org/v1"),
            ascii("-----BEGIN AGE ENCRYPTED FILE-----"));
    private static final Set<PosixFilePermission> DIR_0700 =
            Set.of(OWNER_READ, OWNER_WRITE, OWNER_EXECUTE);
    private static final Set<PosixFilePermission> DIR_0500 =
            Set.of(OWNER_READ, OWNER_EXECUTE);
    private static final Set<PosixFilePermission> FILE_0600 =
            Set.of(OWNER_READ, OWNER_WRITE);
    private static final Set<PosixFilePermission> FILE_0400 =
            Set.of(OWNER_READ);

    @FunctionalInterface
    interface ByteReader { byte[] readBounded(Path file) throws IOException; }

    private final ByteReader reader;

    public TmpfsSecretLoader() { this(TmpfsSecretLoader::readNoFollow); }
    private TmpfsSecretLoader(ByteReader reader) { this.reader = reader; }

    static TmpfsSecretLoader withReader(ByteReader reader) {
        return new TmpfsSecretLoader(Objects.requireNonNull(reader, "reader"));
    }

    @Override
    public Result<SecretStore> load(Path secretDir, Set<String> required) {
        return runLoad(secretDir, required, null);
    }

    @Override
    public Result<SecretStore> loadWithBlocklist(
            Path secretDir, Set<String> required, String blocklistName) {
        return runLoad(secretDir, required,
                Objects.requireNonNull(blocklistName, "blocklistName"));
    }

    private Result<SecretStore> runLoad(Path secretDir, Set<String> required,
            @Nullable String blocklistName) {
        Objects.requireNonNull(secretDir, "secretDir");
        Objects.requireNonNull(required, "required");
        try {
            return loadAll(secretDir, required, blocklistName);
        } catch (IOException e) {
            return failAuth("security.secret.read_failed",
                    "Failed to read secret from tmpfs");
        }
    }

    private Result<SecretStore> loadAll(Path secretDir, Set<String> required,
            @Nullable String blocklistName) throws IOException {
        if (validateDir(secretDir) instanceof Result.Err<Path>(var err)) {
            return Result.err(err);
        }
        Map<String, RedactedSecret> loaded = new HashMap<>();
        for (String name : required) {
            Result<RedactedSecret> sec = readSecret(secretDir, name);
            if (sec instanceof Result.Err<RedactedSecret>(var err)) {
                return Result.err(err);
            }
            loaded.put(name, ((Result.Ok<RedactedSecret>) sec).value());
        }
        return blocklistName == null
                ? Result.ok(SecretStore.of(loaded, Set.of()))
                : readSecret(secretDir, blocklistName)
                        .flatMap(this::parseBlocklist)
                        .map(terms -> SecretStore.of(loaded, terms));
    }

    private Result<Path> validateDir(Path dir) throws IOException {
        PosixFileAttributes a = statNoFollow(dir);
        if (a != null && a.isSymbolicLink()) {
            return failPolicy("security.secret.symlink_rejected",
                    "Symlink secret directories are forbidden");
        }
        if (a == null || !a.isDirectory()) {
            return failAuth("security.secret.dir_invalid",
                    "Secret directory missing or unsafe");
        }
        Set<PosixFilePermission> p = a.permissions();
        if (!DIR_0700.equals(p) && !DIR_0500.equals(p)) {
            return failPolicy("security.secret.unsafe_permissions",
                    "Secret directory permissions must be 0700 or 0500");
        }
        return Result.ok(dir);
    }

    private Result<RedactedSecret> readSecret(Path dir, String name)
            throws IOException {
        if (!SecretStore.isValidName(name)) {
            return failVal("security.secret.invalid_name",
                    "Secret file name is invalid");
        }
        Path file = dir.resolve(name).normalize();
        PosixFileAttributes a = statNoFollow(file);
        if (a != null && a.isSymbolicLink()) {
            return failPolicy("security.secret.symlink_rejected",
                    "Symlink secret files are forbidden");
        }
        if (a == null || !a.isRegularFile()) {
            return failAuth("security.secret.missing",
                    "Required secret file is missing");
        }
        Set<PosixFilePermission> p = a.permissions();
        if (!FILE_0600.equals(p) && !FILE_0400.equals(p)) {
            return failPolicy("security.secret.unsafe_permissions",
                    "Secret file permissions must be 0600 or 0400");
        }
        if (a.size() == 0L || a.size() > MAX_SECRET_BYTES) {
            return failVal("security.secret.invalid_size",
                    "Secret file is empty or exceeds max size");
        }
        byte[] raw = reader.readBounded(file);
        Result<RedactedSecret> res = wrapBytes(raw);
        RedactedSecret.clear(raw);
        return res;
    }

    private Result<RedactedSecret> wrapBytes(byte[] raw) {
        if (raw.length == 0 || raw.length > MAX_SECRET_BYTES) {
            return failVal("security.secret.invalid_size",
                    "Secret file is empty or exceeds max size");
        }
        if (isAllAsciiWhitespace(raw)) {
            return failVal("security.secret.empty",
                    "Secret file contains only whitespace");
        }
        for (byte[] marker : CIPHER_MARKERS) {
            if (containsBytes(raw, marker)) {
                return failAuth("security.secret.corrupted",
                        "Undecrypted SOPS/age ciphertext detected");
            }
        }
        return Result.ok(RedactedSecret.ofBytes(raw));
    }

    private Result<Set<String>> parseBlocklist(RedactedSecret secret) {
        byte[] raw = secret.copyBytes();
        Result<Set<String>> result = decodeBlocklist(raw);
        RedactedSecret.clear(raw);
        return result;
    }

    private Result<Set<String>> decodeBlocklist(byte[] raw) {
        try {
            String decoded = StandardCharsets.UTF_8.newDecoder()
                    .onMalformedInput(CodingErrorAction.REPORT)
                    .onUnmappableCharacter(CodingErrorAction.REPORT)
                    .decode(ByteBuffer.wrap(raw)).toString();
            Set<String> terms = new HashSet<>();
            for (String line : decoded.lines().toList()) {
                String s = line.strip();
                if (!s.isEmpty() && !s.startsWith("#")) { terms.add(s); }
            }
            return terms.isEmpty()
                    ? failVal("security.secret.empty",
                            "Privacy blocklist has no usable entries")
                    : Result.ok(Set.copyOf(terms));
        } catch (CharacterCodingException e) {
            return failAuth("security.secret.corrupted",
                    "Privacy blocklist is not valid UTF-8");
        }
    }
    private static @Nullable PosixFileAttributes statNoFollow(Path path)
            throws IOException {
        try {
            return Files.readAttributes(
                    path, PosixFileAttributes.class, LinkOption.NOFOLLOW_LINKS);
        } catch (NoSuchFileException e) { return null; }
    }
    private static byte[] readNoFollow(Path file) throws IOException {
        try (InputStream in = Files.newInputStream(
                file, StandardOpenOption.READ, LinkOption.NOFOLLOW_LINKS)) {
            return in.readNBytes(MAX_SECRET_BYTES + 1);
        }
    }

    private static boolean isAllAsciiWhitespace(byte[] raw) {
        for (byte b : raw) { if ((b & 0xFF) > 0x20) { return false; } }
        return true;
    }
    private static boolean containsBytes(byte[] data, byte[] target) {
        for (int i = 0; i <= data.length - target.length; i++) {
            int j = 0;
            while (j < target.length && data[i + j] == target[j]) { j++; }
            if (j == target.length) { return true; }
        }
        return false;
    }
    private static byte[] ascii(String s) {
        return s.getBytes(StandardCharsets.US_ASCII);
    }
    private static <T> Result<T> failAuth(String c, String m) {
        return Result.err(new DomainError.AuthFailed(ErrorCode.of(c), m));
    }
    private static <T> Result<T> failPolicy(String c, String m) {
        return Result.err(new DomainError.PolicyDenied(ErrorCode.of(c), m));
    }
    private static <T> Result<T> failVal(String c, String m) {
        return Result.err(new DomainError.Validation(ErrorCode.of(c), m));
    }
}
