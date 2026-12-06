// REQ: REQ-15-117
// REQ: REQ-25-001
package org.meanders.kernel;

/**
 * Canonical validated value record exemplar (ADR-0069).
 *
 * @param value finite unit-interval score in {@code [0.0, 1.0]}
 */
public record ExemplarScore(double value) {

    public static final double MIN = 0.0;
    public static final double MAX = 1.0;

    public ExemplarScore {
        if (!Double.isFinite(value) || value < MIN || value > MAX) {
            throw new IllegalArgumentException(
                    "score must be finite in [0.0, 1.0]: " + value);
        }
    }

    public boolean meets(ExemplarScore threshold) {
        return Double.compare(this.value, threshold.value) >= 0;
    }
}
