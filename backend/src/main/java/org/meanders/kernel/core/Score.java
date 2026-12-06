// REQ: REQ-25-006
package org.meanders.kernel.core;

/** Finite unit-interval score in {@code [0.0, 1.0]} (Part 25). */
public record Score(double value) implements Comparable<Score> {
    public static final double MIN = 0.0;
    public static final double MAX = 1.0;
    public Score {
        if (!Double.isFinite(value) || value < MIN || value > MAX) {
            throw new IllegalArgumentException("score out of [0,1]: " + value);
        }
        value = value == 0.0 ? 0.0 : value;
    }
    public boolean meets(Score t) {
        return Double.compare(value, t.value) >= 0;
    }
    @Override
    public int compareTo(Score o) { return Double.compare(value, o.value); }
}
