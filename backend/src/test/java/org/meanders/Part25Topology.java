// REQ: REQ-25-001
// REQ: REQ-25-004
package org.meanders;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/** Authoritative Part 25 25-module DAG table (ADR-0088, ADR-0097 Gap 238). */
final class Part25Topology {

    static final Map<String, Set<String>> ALLOWED_DEPS = buildTable();

    private Part25Topology() {
    }

    private static Map<String, Set<String>> buildTable() {
        Map<String, Set<String>> m = new HashMap<>();
        putFoundation(m);
        putDataAndKnowledge(m);
        putEnginesDecisionsTop(m);
        return Map.copyOf(m);
    }

    private static void putFoundation(Map<String, Set<String>> m) {
        m.put("kernel", Set.of());
        m.put("security", Set.of("kernel"));
        m.put("observability", Set.of("kernel", "security"));
        m.put("settings", Set.of("kernel", "security", "observability"));
        m.put("storage", Set.of("kernel", "settings", "observability"));
        m.put("jobs", Set.of(
                "kernel", "settings", "security", "observability", "storage"));
        m.put("modelhub", Set.of(
                "kernel", "settings", "observability", "storage", "jobs"));
    }

    private static void putDataAndKnowledge(Map<String, Set<String>> m) {
        Set<String> dataBase = Set.of(
                "kernel", "settings", "security", "observability",
                "storage", "jobs");
        m.put("xenforo", dataBase);
        m.put("google", dataBase);
        m.put("nlp", Set.of(
                "kernel", "settings", "observability", "jobs",
                "modelhub", "xenforo"));
        m.put("embedding", Set.of(
                "kernel", "settings", "observability", "jobs",
                "modelhub", "nlp", "xenforo"));
        m.put("knowledge", Set.of(
                "kernel", "settings", "observability", "jobs",
                "nlp", "embedding", "xenforo"));
        m.put("linkgraph", Set.of(
                "kernel", "settings", "observability", "jobs",
                "xenforo", "knowledge"));
        m.put("retrieval", Set.of(
                "kernel", "settings", "observability", "jobs", "modelhub",
                "nlp", "embedding", "knowledge", "linkgraph", "xenforo"));
        m.put("searchmodel", Set.of(
                "kernel", "settings", "observability", "jobs", "google",
                "xenforo", "nlp", "knowledge", "linkgraph", "retrieval",
                "policy"));
        m.put("policy", Set.of(
                "kernel", "security", "settings", "observability"));
    }

    private static void putEnginesDecisionsTop(Map<String, Set<String>> m) {
        m.put("contentmethods", Set.of(
                "kernel", "settings", "observability", "nlp", "embedding",
                "knowledge", "retrieval", "xenforo", "policy"));
        m.put("linkmethods", Set.of(
                "kernel", "settings", "observability", "nlp", "embedding",
                "knowledge", "linkgraph", "retrieval", "xenforo", "policy"));
        m.put("ranking", Set.of(
                "kernel", "settings", "observability", "jobs", "modelhub",
                "retrieval", "knowledge", "searchmodel", "contentmethods",
                "linkmethods", "policy"));
        m.put("meta", Set.of(
                "kernel", "settings", "observability", "jobs", "modelhub",
                "policy", "searchmodel", "contentmethods", "linkmethods",
                "ranking"));
        m.put("ledger", Set.of(
                "kernel", "settings", "security", "observability", "policy",
                "contentmethods", "retrieval", "knowledge", "ranking",
                "xenforo", "google"));
        m.put("bridge", Set.of(
                "kernel", "settings", "security", "observability", "policy",
                "ledger", "ranking", "xenforo"));
        m.put("mcp", Set.of(
                "kernel", "security", "settings", "observability", "jobs",
                "modelhub", "policy", "retrieval", "knowledge", "linkgraph",
                "searchmodel", "ranking", "meta", "ledger", "bridge",
                "operations"));
        m.put("web", Set.of(
                "kernel", "security", "settings", "observability", "jobs",
                "modelhub", "policy", "retrieval", "knowledge", "linkgraph",
                "searchmodel", "ranking", "meta", "ledger", "bridge",
                "mcp", "operations"));
        m.put("operations", Set.of(
                "kernel", "settings", "security", "observability", "storage",
                "jobs", "modelhub", "xenforo", "embedding", "knowledge",
                "retrieval", "ranking", "bridge"));
    }

    static List<String> topologicalOrder(Map<String, Set<String>> deps) {
        Map<String, Integer> inDegree = new HashMap<>();
        Map<String, List<String>> reverse = new HashMap<>();
        for (String mod : deps.keySet()) {
            inDegree.put(mod, 0);
            reverse.put(mod, new ArrayList<>());
        }
        for (var entry : deps.entrySet()) {
            for (String dep : entry.getValue()) {
                inDegree.merge(entry.getKey(), 1, Integer::sum);
                List<String> dependents = reverse.get(dep);
                if (dependents == null) {
                    throw new IllegalStateException("Unknown module: " + dep);
                }
                dependents.add(entry.getKey());
            }
        }
        return kahnSort(inDegree, reverse);
    }

    private static List<String> kahnSort(
            Map<String, Integer> inDegree,
            Map<String, List<String>> reverse) {
        Deque<String> queue = new ArrayDeque<>();
        for (var e : inDegree.entrySet()) {
            if (e.getValue() == 0) {
                queue.add(e.getKey());
            }
        }
        List<String> order = new ArrayList<>();
        while (!queue.isEmpty()) {
            String cur = queue.removeFirst();
            order.add(cur);
            for (String next : reverse.getOrDefault(cur, List.of())) {
                int rem = inDegree.merge(next, -1, Integer::sum);
                if (rem == 0) {
                    queue.addLast(next);
                }
            }
        }
        return order;
    }
}
