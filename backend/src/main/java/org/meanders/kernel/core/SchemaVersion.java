// REQ: REQ-25-006
package org.meanders.kernel.core;

/** Positive integer schema version for events and contracts (Part 25). */
public record SchemaVersion(int value) implements Comparable<SchemaVersion> {
    public static final SchemaVersion V1 = new SchemaVersion(1);
    public SchemaVersion {
        if (value < 1) { throw new IllegalArgumentException("version < 1"); }
    }
    public String label() { return "v" + value; }
    @Override
    public int compareTo(SchemaVersion o) {
        return Integer.compare(value, o.value);
    }
}
