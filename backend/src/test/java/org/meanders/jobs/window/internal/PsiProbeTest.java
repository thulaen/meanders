// REQ: REQ-14-078
package org.meanders.jobs.window.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.OptionalDouble;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** PSI parsing, missing-file drift, bad-line tolerance. */
class PsiProbeTest {

    private static final String PRESSURE = """
            some avg10=12.50 avg60=3.20 avg300=0.80 total=1
            full avg10=4.00 avg60=1.10 avg300=0.20 total=2
            """;

    private static final String STAT = """
            anon 1048576
            file 2097152
            slab_reclaimable 65536
            slab_unreclaimable 131072
            sock 4096
            """;

    @TempDir
    private Path tmp;

    @Test
    void parsesRealisticPressureAndStatFiles()
            throws IOException {
        Path pressure = write("pressure", PRESSURE);
        Path stat = write("memory.stat", STAT);
        PsiProbe.Sample sample =
                PsiProbe.ofPaths(pressure, stat).read();
        assertThat(sample.someAvg10())
                .isEqualTo(OptionalDouble.of(0.125));
        assertThat(sample.fullAvg10())
                .isEqualTo(OptionalDouble.of(0.04));
        assertThat(sample.nonReclaimableBytes())
                .isEqualTo(1048576L + 131072L);
    }

    @Test
    void missingFilesDegradeWithoutThrowing() {
        PsiProbe.Sample sample = PsiProbe.ofPaths(
                tmp.resolve("no-pressure"),
                tmp.resolve("no-stat")).read();
        assertThat(sample.someAvg10().isPresent())
                .isFalse();
        assertThat(sample.fullAvg10().isPresent())
                .isFalse();
        assertThat(sample.nonReclaimableBytes()).isEqualTo(
                PsiProbe.Sample.UNKNOWN_BYTES);
    }

    @Test
    void malformedLinesAreTolerated() throws IOException {
        Path pressure = write("pressure", """
                garbage line
                some 42.0 xxx
                some avg10=banana avg60=x
                full avg10=
                some avg10=-3.0 avg60=0
                """);
        Path stat = write("memory.stat", """
                anon not-a-number
                slab_unreclaimable 512
                broken
                """);
        PsiProbe.Sample sample =
                PsiProbe.ofPaths(pressure, stat).read();
        assertThat(sample.someAvg10().isPresent())
                .isFalse();
        assertThat(sample.fullAvg10().isPresent())
                .isFalse();
        assertThat(sample.nonReclaimableBytes())
                .isEqualTo(512L);
    }

    @Test
    void presentStatWithoutKeysReadsZero()
            throws IOException {
        Path pressure = write("pressure", PRESSURE);
        Path stat = write("memory.stat", """
                file 100
                sock 200
                """);
        PsiProbe.Sample sample =
                PsiProbe.ofPaths(pressure, stat).read();
        assertThat(sample.nonReclaimableBytes()).isEqualTo(
                0L);
    }

    @Test
    void parseEdgesThroughTempFiles() throws IOException {
        Path stat = write("memory.stat", "anon 0\n");
        assertThat(probe("""
                some avg10=0.00 avg60=0 avg300=0 total=1
                """, stat).someAvg10())
                .isEqualTo(OptionalDouble.of(0.0));
        assertThat(probe("", stat).someAvg10().isPresent())
                .isFalse();
        assertThat(probe("""
                some avg10=101.0 avg60=0 avg300=0 total=1
                """, stat).someAvg10().isPresent())
                .isFalse();
        assertThat(probe("""
                full avg10=4.00 avg60=0 avg300=0 total=1
                """, stat).someAvg10().isPresent())
                .isFalse();
        assertThat(probe("""
                some avg60=1.0 avg300=0 total=1
                """, stat).someAvg10().isPresent())
                .isFalse();
    }

    @Test
    void sampleBoundsAcceptUnknownRejectBelow()
            throws IOException {
        Path stat = write("memory.stat", "anon 0\n");
        assertThat(probe("", stat)
                .nonReclaimableBytes()).isEqualTo(0L);
        PsiProbe.Sample unknown = new PsiProbe.Sample(
                OptionalDouble.empty(),
                OptionalDouble.empty(),
                PsiProbe.Sample.UNKNOWN_BYTES);
        assertThat(unknown.nonReclaimableBytes())
                .isEqualTo(-1L);
        assertThatThrownBy(() -> new PsiProbe.Sample(
                OptionalDouble.empty(),
                OptionalDouble.empty(), -2L))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void tabAndInteriorBlanksAreTolerated()
            throws IOException {
        Path pressure = write("pressure", PRESSURE);
        Path stat = write("memory.stat",
                "anon\t5\nanon 5 6\n");
        assertThat(PsiProbe.ofPaths(pressure, stat)
                .read().nonReclaimableBytes()).isEqualTo(5L);
    }

    @Test
    void memValueIgnoresGarbageAndNegatives()
            throws IOException {
        Path pressure = write("pressure", PRESSURE);
        Path stat = write("memory.stat", """
                anon 7
                anon -7
                anon xx
                anon 3
                other 99
                """);
        assertThat(PsiProbe.ofPaths(pressure, stat).read()
                .nonReclaimableBytes()).isEqualTo(10L);
        Path empty = write("empty.stat", "");
        assertThat(PsiProbe.ofPaths(pressure, empty).read()
                .nonReclaimableBytes()).isEqualTo(0L);
    }

    @Test
    void systemFactoryExists() {
        assertThat(PsiProbe.system()).isNotNull();
    }

    private Path write(String name, String body)
            throws IOException {
        Path file = tmp.resolve(name);
        Files.write(file,
                body.getBytes(StandardCharsets.UTF_8));
        return file;
    }

    private PsiProbe.Sample probe(String pressureBody,
            Path stat) throws IOException {
        return PsiProbe.ofPaths(write("pressure",
                pressureBody), stat).read();
    }
}
