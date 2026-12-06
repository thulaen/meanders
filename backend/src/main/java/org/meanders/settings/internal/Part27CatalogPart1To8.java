// REQ: REQ-27-001
package org.meanders.settings.internal;

import static org.meanders.settings.internal.SettingBuilder.OA_H_A;
import static org.meanders.settings.internal.SettingBuilder.OA_H_P;
import static org.meanders.settings.internal.SettingBuilder.OA_R_P;
import static org.meanders.settings.internal.SettingBuilder.OP_H_P;
import static org.meanders.settings.internal.SettingBuilder.O_H_A;
import static org.meanders.settings.internal.SettingBuilder.O_H_P;
import static org.meanders.settings.internal.SettingBuilder.O_H_S;
import static org.meanders.settings.internal.SettingBuilder.O_R_A;
import static org.meanders.settings.internal.SettingBuilder.d;
import static org.meanders.settings.internal.SettingBuilder.r;

import java.util.Set;

/** Part 27 configuration registry entries owned by Parts 1 through 8. */
interface Part27CatalogPart1To8 {

    static void register(SettingBuilder b) {
        addParts1To4(b);
        addParts5To7(b);
        addPart8(b);
    }

    private static void addParts1To4(SettingBuilder b) {
        b.i("holdout.share_pct", 1, r(5, 1, 20), "percent of pages", O_H_P);
        b.i("chunking.max_tokens", 2, r(8000, 1000, 8000), "tokens", OA_H_P);
        b.i("chunking.day_max_tokens", 2, r(1024, 512, 1024), "tokens", OA_H_A);
        b.i("chunking.target_tokens", 2, r(1000, 200, 4000), "tokens", O_H_P);
        b.i("chunking.min_tokens", 2, r(100, 50, 500), "tokens", O_H_P);
        b.i("temporal.closed_workflow_retention_days", 3,
                r(14, 7, 60), "days", O_R_A);
        b.i("worker.clock_skew_max_seconds", 3, r(2, 1, 30), "seconds", OP_H_P);
        b.i("metrics.retention_days", 4, r(15, 7, 90), "days", O_R_A);
        b.i("metrics.retention_size_gb", 4, r(2, 1, 10), "GB", O_R_A);
        b.i("logs.retention_size_gb", 4, r(4, 1, 32), "GB", O_R_A);
        b.i("traces.retention_days", 4, r(14, 7, 90), "days", O_R_A);
        b.i("traces.retention_size_gb", 4, r(2, 1, 16), "GB", O_R_A);
        b.i("postgres.wal.max_local_gb", 4, r(8, 2, 32), "GB", O_H_A);
        b.i("opensearch.knn.circuit_breaker_mb", 4,
                r(256, 128, 512), "MB", O_R_A);
        b.i("opensearch.bool.max_clause_count", 4,
                r(4096, 1024, 16384), "clauses", O_R_A);
        b.i("opensearch.watermark.low_pct", 4, r(80, 70, 90), "percent", O_H_A);
        b.i("opensearch.watermark.high_pct", 4,
                r(92, 85, 95), "percent", O_H_A);
        b.i("opensearch.watermark.flood_stage_pct", 4,
                r(97, 90, 98), "percent", O_H_A);
        b.i("kafka.log.retention_hours", 4, r(168, 48, 336), "hours", O_R_A);
        b.i("kafka.log.retention_bytes_gb", 4, r(4, 1, 16), "GB", O_R_A);
        b.i("docker.log.max_size_mb", 4, r(50, 10, 200), "MB", O_R_A);
        b.i("docker.log.max_files", 4, r(3, 2, 10), "files", O_R_A);
        b.i("storage.inode_warn_pct", 4, r(80, 70, 95), "percent", O_H_A);
        b.wall("scheduler.quiet_hours_start", 4, "01:00", O_H_P);
        b.wall("scheduler.quiet_hours_end", 4, "06:00", O_H_P);
        b.i("storage.free_warn_pct", 4, r(20, 10, 40), "percent free", O_H_P);
        b.i("storage.free_stop_pct", 4, r(8, 5, 30), "percent free", O_H_P);
        b.i("storage.free_hard_pct", 4, r(3, 2, 15), "percent free", O_H_P);
    }

    private static void addParts5To7(SettingBuilder b) {
        b.i("guard.fresh.ga4_lag_days", 5, r(2, 1, 3), "days", O_H_A);
        b.i("retention.rendered_text_days", 5, r(90, 30, 365), "days", O_H_P);
        b.i("retention.rejected_raw_days", 5, r(30, 7, 90), "days", O_H_P);
        b.i("crawl.concurrency", 5, r(1, 1, 4), "concurrent requests", O_H_P);
        b.i("migration.parallel_run_weeks", 5, r(2, 1, 8), "weeks", O_H_P);
        b.i("wikidata.min_distinct_threads", 5,
                r(3, 2, 20), "distinct threads", O_H_A);
        b.dec("nlp.corenlp.english_min_confidence", 6,
                d("0.85", "0.50", "0.99"), "confidence", O_H_A);
        b.i("nlp.corenlp.max_sentence_tokens", 6,
                r(120, 40, 250), "tokens", O_H_A);
        b.i("nlp.corenlp.max_mentions_per_post", 6,
                r(250, 50, 1000), "mentions", O_H_A);
        b.i("nlp.corenlp.post_timeout_seconds", 6,
                r(30, 5, 120), "seconds", O_H_A);
        b.i("retrieval.first_pass.candidates", 6,
                r(200, 50, 1000), "candidates", O_H_P);
        b.i("retrieval.rerank.top_n", 6, r(50, 10, 200), "candidates", O_H_P);
        b.dec("retrieval.late_interaction.min_gain", 6,
                d("0.01", "0.001", "0.05"), "absolute nDCG@10", O_H_P);
        b.i("retrieval.lora.rank", 6, r(16, 4, 64), "rank", O_H_P);
        b.opt("retrieval.sparse.batch_mode", 6, "doc-only",
                Set.of("doc-only", "asymmetric"), O_H_P);
        b.i("knowledge.embeddings.dim", 6,
                r(1024, 256, 2048), "dimensions", OA_R_P);
        b.dec("knowledge.graphrag.min_support_score", 6,
                d("0.60", "0.30", "0.95"), "score", O_H_P);
        b.flag("knowledge.rotate_embeddings", 6);
        b.flag("knowledge.complex_embeddings", 6);
        b.flag("knowledge.temporal_graph", 6);
        b.flag("knowledge.graphrag", 6);
        b.flag("retrieval.lora_continual_learning", 6);
        b.flag("retrieval.sparse_asymmetric", 6);
        b.i("methods.synthesis.rejected_retention_days", 7,
                r(90, 30, 365), "days", O_H_P);
        b.flag("methods.synthesis_loop", 7);
    }

    private static void addPart8(SettingBuilder b) {
        addPart8Settings(b);
        addPart8Flags(b);
    }

    private static void addPart8Settings(SettingBuilder b) {
        b.i("ranking.retrain.min_new_labels", 8,
                r(200, 50, 5000), "labels", O_H_P);
        b.i("ranking.audit.sample_per_week", 8,
                r(20, 5, 200), "labels per week", O_H_P);
        b.i("ranking.audit.min_agreement", 8, r(80, 50, 99), "percent", O_H_P);
        b.i("ranking.eval.min_set_size", 8,
                r(500, 100, 10000), "labeled pairs", O_H_P);
        b.i("ranking.shadow.min_decisions", 8,
                r(50, 10, 1000), "decisions", O_H_P);
        b.i("evidence.sample.min_pages", 8, r(30, 10, 500), "pages", O_H_P);
        b.i("evidence.did.window_weeks", 8, r(6, 4, 8), "weeks", O_H_S);
        b.i("ranking.conformal.window_days", 8, r(90, 30, 365), "days", O_H_P);
        b.i("ranking.conformal.min_samples", 8,
                r(200, 50, 5000), "samples", O_H_P);
        b.dec("ranking.conformal.alpha", 8,
                d("0.05", "0.01", "0.20"), "miscoverage ratio", O_H_P);
        b.dec("ranking.active_learning.control_ratio", 8,
                d("0.20", "0.05", "0.50"), "ratio", O_H_P);
        b.i("ranking.ips.window_days", 8, r(90, 30, 365), "days", O_H_P);
        b.dec("ranking.ips.min_propensity", 8,
                d("0.10", "0.01", "0.50"), "propensity", O_H_P);
        b.opt("ranking.autotuner.pareto_point", 8, "BALANCED",
                Set.of("BALANCED"), O_H_P);
        b.i("ranking.interleaving.min_sessions", 8,
                r(50, 20, 1000), "sessions", O_H_P);
        b.i("ranking.cascade.max_thinking_tokens", 8,
                r(2048, 256, 4096), "tokens", O_H_P);
        b.i("ranking.cascade.verdict_reserve_tokens", 8,
                r(512, 128, 1024), "tokens", O_H_P);
        b.i("ranking.cascade.max_items_per_run", 8,
                r(100, 10, 1000), "items", O_H_P);
        b.i("ranking.cascade.trace_retention_days", 8,
                r(90, 30, 365), "days", O_H_P);
        b.i("ranking.rlaif.decay_half_life_days", 8,
                r(60, 14, 365), "days", O_H_P);
        b.dec("ranking.rlaif.audit_sample_rate", 8,
                d("0.10", "0.01", "0.50"), "ratio", O_H_P);
    }

    private static void addPart8Flags(SettingBuilder b) {
        b.flag("ranking.conformal_prediction", 8);
        b.flag("ranking.active_learning", 8);
        b.flag("ranking.position_bias_ips", 8);
        b.flag("ranking.pareto_autotuner", 8);
        b.flag("ranking.interleaving_eval", 8);
        b.flag("ranking.rlaif_judge", 8);
        b.flag("ranking.reasoning_cascade", 8);
    }
}
