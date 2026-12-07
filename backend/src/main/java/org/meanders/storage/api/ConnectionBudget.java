// REQ: REQ-04-069
// REQ: REQ-04-075
// REQ: REQ-25-007
package org.meanders.storage.api;

import java.util.Map;
import java.util.Objects;

/** Per-client connection maxima inside the 30-conn budget. */
public record ConnectionBudget(
        Map<String, Integer> maxima, int maxConnections) {

    /** Lowest supported server maximum (Part 34 proof). */
    public static final int MIN_MAX_CONNECTIONS = 28;
    /** Highest supported server maximum (Part 34 proof). */
    public static final int MAX_MAX_CONNECTIONS = 32;
    /** Hard ceiling on pooled connections (Part 34 proof). */
    public static final int MAX_TOTAL = 30;

    public ConnectionBudget {
        Objects.requireNonNull(maxima, "maxima");
        if (maxima.isEmpty()) {
            throw new IllegalArgumentException("maxima empty");
        }
        checkEntries(maxima);
        if (maxConnections < MIN_MAX_CONNECTIONS
                || maxConnections > MAX_MAX_CONNECTIONS) {
            throw new IllegalArgumentException(
                    "maxConnections must be 28..32");
        }
        int sum = totalOf(maxima);
        if (sum > MAX_TOTAL) {
            throw new IllegalArgumentException(
                    "total exceeds 30 connections");
        }
        if (sum > maxConnections) {
            throw new IllegalArgumentException(
                    "total exceeds maxConnections");
        }
        maxima = Map.copyOf(maxima);
    }

    private static void checkEntries(
            Map<String, Integer> maxima) {
        for (var entry : maxima.entrySet()) {
            String key = entry.getKey();
            if (key == null || key.isBlank()) {
                throw new IllegalArgumentException(
                        "client name blank");
            }
            Integer share = entry.getValue();
            if (share == null || share <= 0) {
                throw new IllegalArgumentException(
                        "share must be > 0");
            }
        }
    }

    private static int totalOf(Map<String, Integer> maxima) {
        int sum = 0;
        for (int share : maxima.values()) {
            sum += share;
        }
        return sum;
    }

    /** Sum of all per-client maxima. */
    public int total() {
        return totalOf(maxima);
    }

    /** Maximum connections reserved for one client. */
    public int shareFor(String client) {
        Objects.requireNonNull(client, "client");
        Integer share = maxima.get(client);
        if (share == null) {
            throw new IllegalArgumentException(
                    "unknown client: " + client);
        }
        return share;
    }
}
