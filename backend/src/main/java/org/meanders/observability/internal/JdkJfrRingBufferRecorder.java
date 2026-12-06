// REQ: REQ-14-028
// REQ: REQ-30-005
package org.meanders.observability.internal;

import java.io.IOException;
import java.nio.file.*;
import java.text.ParseException;
import java.time.Clock;
import java.util.*;
import java.util.function.Consumer;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import jdk.jfr.Configuration;
import jdk.jfr.Recording;
import jdk.jfr.RecordingState;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;
import org.meanders.observability.api.IncidentKey;
import org.meanders.observability.api.JfrRingBufferRecorder;

/** JDK 25 continuous JFR ring-buffer recorder with bounded dump rotation. */
public final class JdkJfrRingBufferRecorder implements JfrRingBufferRecorder {

    static final List<String> REDACTED_EVENTS = List.of(
            "jdk.InitialEnvironmentVariable", "jdk.InitialSystemProperty",
            "jdk.JVMInformation", "jdk.SystemProcess", "jdk.ProcessStart",
            "jdk.InitialSecurityProperty", "jdk.JavaAgent", "jdk.NativeAgent");

    private static final ErrorCode ERR_STATE =
            ErrorCode.of("observability.jfr.invalid_state");
    private static final ErrorCode ERR_IO =
            ErrorCode.of("observability.jfr.dump_failed");

    @FunctionalInterface
    interface Dumper { void dump(Recording rec, Path out) throws IOException; }

    record DumpEntry(Path path, long epochMs, long seq) { }

    private final Config config;
    private final Clock clock;
    private final String profileName;
    private final Consumer<Recording> starter;
    private final Dumper dumper;
    private final Pattern dumpNamePattern;
    private @Nullable Recording recording;
    private boolean closed;
    private long dumpSeq;

    public JdkJfrRingBufferRecorder(Config config, Clock clock) {
        this(config, clock, "default", Recording::start, Recording::dump);
    }

    JdkJfrRingBufferRecorder(
            Config config, Clock clock, String profileName,
            Consumer<Recording> starter, Dumper dumper) {
        this.config = Objects.requireNonNull(config, "config");
        this.clock = Objects.requireNonNull(clock, "clock");
        this.profileName = Objects.requireNonNull(profileName, "profileName");
        this.starter = Objects.requireNonNull(starter, "starter");
        this.dumper = Objects.requireNonNull(dumper, "dumper");
        this.dumpNamePattern = Pattern.compile("^jfr-"
                + Pattern.quote(config.serviceName())
                + "-(-?\\d{1,19})-(\\d{19})-[0-9a-f]{16}\\.jfr$");
    }

    @Override
    public synchronized Result<Boolean> start() {
        if (closed) {
            return Result.err(new DomainError.Conflict(
                    ERR_STATE, "JFR recorder already closed"));
        }
        if (recording != null) {
            if (recording.getState() == RecordingState.RUNNING) {
                return Result.ok(false);
            }
            recording.close();
            recording = null;
        }
        Configuration cfg;
        try {
            cfg = Configuration.getConfiguration(profileName);
        } catch (IOException | ParseException ex) {
            return Result.err(new DomainError.Internal(
                    ERR_IO, "Failed to load JFR profile"));
        }
        Recording rec = new Recording(cfg);
        try {
            configureAndStart(rec);
            this.recording = rec;
            return Result.ok(true);
        } catch (IllegalStateException ex) {
            rec.close();
            return Result.err(new DomainError.Internal(
                    ERR_IO, "Failed to start JFR recording"));
        }
    }

    private void configureAndStart(Recording rec) {
        for (String ev : REDACTED_EVENTS) { rec.disable(ev); }
        rec.setName("meanders-" + config.serviceName());
        rec.setToDisk(true);
        rec.setMaxAge(config.maxAge());
        rec.setMaxSize(config.maxSizeBytes());
        starter.accept(rec);
    }

    @Override
    public synchronized Result<Path> dump(IncidentKey incidentKey) {
        Objects.requireNonNull(incidentKey, "incidentKey");
        if (!isRunning()) {
            return Result.err(new DomainError.Conflict(
                    ERR_STATE, "JFR recorder is not running"));
        }
        Recording active = Objects.requireNonNull(recording);
        try {
            Path realRoot = config.dataRoot().toRealPath();
            Path realDir = prepareDumpDir(realRoot);
            if (!realDir.startsWith(realRoot)) {
                return Result.err(new DomainError.PolicyDenied(
                        ERR_IO, "Dump directory escapes configured data root"));
            }
            Path target = nextDumpTarget(realDir, incidentKey);
            writeDumpAtomically(active, realDir, target);
            pruneEntries(listDumpsNewestFirst(realDir), target);
            return Result.ok(target);
        } catch (IOException | IllegalStateException ex) {
            return Result.err(new DomainError.Internal(
                    ERR_IO, "Failed to write JFR dump"));
        }
    }

    private Path prepareDumpDir(Path realRoot) throws IOException {
        Path cur = realRoot;
        for (Path seg : config.dataRoot().relativize(config.dumpDirectory())) {
            if (seg.toString().isEmpty()) { continue; }
            cur = cur.resolve(seg);
            if (Files.isSymbolicLink(cur)) { return Path.of(""); }
            if (!Files.exists(cur, LinkOption.NOFOLLOW_LINKS)) {
                Files.createDirectory(cur);
            }
        }
        return cur.toRealPath();
    }

    private Path nextDumpTarget(Path realDir, IncidentKey incidentKey) {
        long epochMs = clock.instant().toEpochMilli();
        Path target;
        do {
            String name = String.format(Locale.ROOT,
                    "jfr-%s-%d-%019d-%s.jfr", config.serviceName(),
                    epochMs, ++dumpSeq, incidentKey.shortId());
            target = realDir.resolve(name);
        } while (Files.exists(target, LinkOption.NOFOLLOW_LINKS));
        return target;
    }

    private void writeDumpAtomically(
            Recording active, Path realDir, Path target) throws IOException {
        Path tmp = Files.createTempFile(realDir, ".jfr-tmp-", ".part");
        try {
            dumper.dump(active, tmp);
            Files.move(tmp, target, StandardCopyOption.ATOMIC_MOVE);
        } catch (IOException | IllegalStateException ex) {
            Files.deleteIfExists(tmp);
            throw ex;
        }
    }

    void pruneEntries(List<DumpEntry> dumps, Path protectedTarget)
            throws IOException {
        long totalBytes = 0L;
        int kept = 0;
        boolean byteCapHit = false;
        for (DumpEntry entry : dumps) {
            Path file = entry.path();
            long size;
            try {
                size = Files.size(file);
            } catch (NoSuchFileException ignored) {
                continue;
            }
            if (file.equals(protectedTarget)) {
                totalBytes += size;
                kept++;
            } else if (kept >= config.maxRetainedDumps() || byteCapHit
                    || totalBytes + size > config.maxSizeBytes()) {
                byteCapHit = true;
                Files.deleteIfExists(file);
            } else {
                totalBytes += size;
                kept++;
            }
        }
    }

    private List<DumpEntry> listDumpsNewestFirst(Path realDir)
            throws IOException {
        List<DumpEntry> entries = new ArrayList<>();
        try (DirectoryStream<Path> ds =
                     Files.newDirectoryStream(realDir, "jfr-*.jfr")) {
            for (Path p : ds) {
                DumpEntry entry = parseDumpEntry(p);
                if (entry != null) { entries.add(entry); }
            }
        }
        entries.sort(Comparator.comparingLong(DumpEntry::epochMs)
                .thenComparingLong(DumpEntry::seq).reversed());
        return entries;
    }

    private @Nullable DumpEntry parseDumpEntry(Path p) {
        if (!Files.isRegularFile(p, LinkOption.NOFOLLOW_LINKS)) { return null; }
        Matcher m = dumpNamePattern.matcher(
                Objects.requireNonNull(p.getFileName()).toString());
        if (!m.matches()) { return null; }
        try {
            return new DumpEntry(p, Long.parseLong(m.group(1)),
                    Long.parseLong(m.group(2)));
        } catch (NumberFormatException ignored) {
            return null;
        }
    }

    @Override public synchronized boolean isRunning() {
        return recording != null
                && recording.getState() == RecordingState.RUNNING;
    }

    @Override public synchronized void close() {
        closed = true;
        if (recording != null) {
            recording.close();
            recording = null;
        }
    }
}
