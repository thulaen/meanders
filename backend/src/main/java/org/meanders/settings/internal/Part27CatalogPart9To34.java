// REQ: REQ-27-001
package org.meanders.settings.internal;

import static org.meanders.settings.internal.SettingBuilder.OA_H_A;
import static org.meanders.settings.internal.SettingBuilder.OA_H_P;
import static org.meanders.settings.internal.SettingBuilder.OA_R_A;
import static org.meanders.settings.internal.SettingBuilder.OA_R_S;
import static org.meanders.settings.internal.SettingBuilder.OP_H_A;
import static org.meanders.settings.internal.SettingBuilder.OP_H_P;
import static org.meanders.settings.internal.SettingBuilder.O_H_A;
import static org.meanders.settings.internal.SettingBuilder.O_H_P;
import static org.meanders.settings.internal.SettingBuilder.O_R_A;
import static org.meanders.settings.internal.SettingBuilder.d;
import static org.meanders.settings.internal.SettingBuilder.r;

import java.util.List;
import org.meanders.settings.api.SettingConstraint.IntListRange;
import org.meanders.settings.api.SettingConstraint.WeekendTimeRange;
import org.meanders.settings.api.SettingPolicy.Meta;
import org.meanders.settings.api.SettingValue.IntListVal;
import org.meanders.settings.api.SettingValue.WeekendTimeVal;
import org.meanders.settings.api.WeekendTime;

/** Part 27 configuration registry entries owned by Parts 9 through 34. */
interface Part27CatalogPart9To34 {

    static void register(SettingBuilder b) {
        addPart9(b);
        addParts10To13(b);
        addParts14To22(b);
        addParts23To26(b);
        addParts28To34(b);
    }

    private static void addPart9(SettingBuilder b) {
        addPart9PlanAndSupport(b);
        addPart9ChecksAndPublish(b);
    }

    private static void addPart9PlanAndSupport(SettingBuilder b) {
        b.i("guard.fresh.gsc_lag_days", 9, r(3, 3, 5), "days", O_H_A);
        b.i("ledger.run.max_articles", 9, r(4, 1, 4), "articles", O_H_A);
        b.i("ledger.pull.days", 9, r(90, 28, 90), "days", O_H_A);
        b.i("ledger.candidate.min_impressions", 9,
                r(20, 20, 100), "impressions", O_H_A);
        b.i("ledger.link.max_per_run", 9, r(1, 1, 3), "links per page", O_H_P);
        b.i("ledger.link.min_gap_days", 9, r(7, 1, 30), "days", O_H_P);
        b.i("ledger.link.max_30_days", 9, r(4, 1, 10), "links per page", O_H_P);
        b.i("ledger.link.sibling_max", 9, r(1, 0, 3), "links", O_H_P);
        b.i("ledger.link.total_min", 9, r(1, 0, 5), "links per article", O_H_P);
        b.i("ledger.link.total_max", 9,
                r(2, 1, 10), "links per article", O_H_P);
        b.i("ledger.anchor.close_max_30", 9,
                r(1, 1, 5), "anchors per page", O_H_P);
        b.i("ledger.support.spacing_days", 9, r(14, 14, 30), "days", O_H_A);
        b.i("ledger.support.round1_max", 9, r(3, 1, 3), "articles", O_H_A);
        b.i("ledger.support.hold_weeks", 9, r(8, 8, 16), "weeks", O_H_A);
        b.i("ledger.support.graduate_position", 9,
                r(7, 1, 7), "search position", O_H_A);
        b.i("ledger.support.improve_places", 9,
                r(3, 3, 10), "positions", O_H_A);
        b.i("ledger.support.round2_max", 9, r(2, 1, 2), "articles", O_H_A);
        b.i("ledger.plan.expiry_hours", 9, r(48, 24, 48), "hours", O_H_A);
        b.i("ledger.plan.late_approval_hours", 9,
                r(24, 12, 24), "hours", O_H_A);
    }

    private static void addPart9ChecksAndPublish(SettingBuilder b) {
        b.i("ledger.check.pub_max", 9, r(8, 1, 50), "rows", O_H_P);
        b.i("ledger.check.rank_max", 9, r(10, 1, 100), "pages", O_H_P);
        b.i("ledger.check.rank_age_days", 9, r(14, 7, 14), "days", O_H_A);
        b.i("ledger.check.index_days", 9, r(28, 28, 42), "days", O_H_A);
        b.i("ledger.check.index_max", 9, r(10, 1, 100), "rows", O_H_P);
        b.i("ledger.group.demote_min", 9, r(5, 3, 5), "articles", O_H_A);
        b.dec("ledger.group.demote_ratio", 9,
                d("0.20", "0.20", "0.40"), "ratio", O_H_A);
        b.i("ledger.group.demote_age_weeks", 9, r(6, 6, 12), "weeks", O_H_A);
        b.i("ledger.tier.t1_pos", 9, r(8, 2, 20), "search position", O_H_P);
        b.i("ledger.tier.t2_pos", 9, r(31, 21, 100), "search position", O_H_P);
        b.i("ledger.tier.t4_pos", 9, r(1, 1, 3), "search position", O_H_P);
        b.dec("ledger.throttle.ratio", 9,
                d("0.30", "0.15", "0.30"), "ratio", O_H_A);
        b.i("ledger.throttle.window_days", 9, r(60, 30, 60), "days", O_H_A);
        b.i("ledger.throttle.max_articles", 9, r(2, 1, 2), "articles", O_H_A);
        b.i("ledger.publish.not_found_days", 9, r(42, 28, 42), "days", O_H_A);
        b.i("ledger.publish.min_age_days", 9, r(3, 1, 14), "days", O_H_P);
        b.i("ledger.publish.max_searches", 9, r(8, 1, 50), "searches", O_H_P);
        b.i("ledger.read.days", 9, r(120, 30, 365), "days", O_H_P);
        b.i("ledger.dup.max_tries", 9, r(3, 1, 3), "tries", O_H_A);
    }

    private static void addParts10To13(SettingBuilder b) {
        b.i("addon.poll.interval_minutes", 10, r(5, 1, 60), "minutes", O_H_P);
        b.i("addon.request.max_body_kib", 10,
                r(1024, 64, 8192), "KiB", O_H_P);
        b.i("addon.request.max_per_minute", 10,
                r(60, 10, 600), "requests per minute per endpoint", O_H_P);
        b.i("addon.request.timestamp_window_minutes", 10,
                r(5, 1, 15), "minutes", O_H_P);
        b.i("addon.reject.note_max_chars", 10,
                r(200, 50, 1000), "characters", O_H_P);
        b.i("addon.health.green_max_intervals", 10,
                r(2, 1, 5), "poll intervals", O_H_P);
        b.i("addon.health.amber_max_intervals", 10,
                r(6, 2, 20), "poll intervals", O_H_P);
        b.i("addon.health.error_window_minutes", 10,
                r(60, 15, 1440), "minutes", O_H_P);
        b.i("addon.health.cron_stale_minutes", 10,
                r(60, 15, 1440), "minutes", O_H_P);
        b.i("mcp.approval.inbox_expiry_hours", 11,
                r(72, 24, 168), "hours", O_H_A);
        b.i("mcp.response.max_bytes", 11,
                r(65536, 16384, 262144), "bytes", O_H_A);
        b.i("policy.smt.timeout_ms", 11,
                r(2000, 500, 30000), "milliseconds", O_H_P);
        b.i("policy.preference.min_decisions", 11,
                r(20, 5, 500), "decisions", O_H_P);
        b.dec("policy.prv.min_step_score", 11,
                d("0.40", "0.10", "0.90"), "score", O_H_P);
        b.flag("policy.smt_invariants", 11);
        b.flag("policy.owner_preference_model", 11);
        b.flag("policy.process_reward_verifier", 11);
        b.i("security.recovery_codes.count", 13, r(10, 8, 20), "codes", OA_H_P);
        b.i("security.recovery_codes.length", 13,
                r(20, 16, 64), "characters", OA_H_P);
        b.i("security.recovery_codes.warn_below", 13,
                r(3, 1, 5), "codes", O_H_P);
        b.i("supply_chain.min_package_age_days", 13,
                r(7, 3, 30), "days", O_H_A);
    }

    private static void addParts14To22(SettingBuilder b) {
        addParts14To21(b);
        addPart22(b);
    }

    private static void addParts14To21(SettingBuilder b) {
        b.custom("reliability.degradation.thresholds_pct", 14,
                new IntListVal(List.of(75, 82, 88, 93)),
                new IntListRange(4, 4, 50, 98, true),
                new Meta("percent", O_H_A));
        b.i("postgres.statement_timeout_ms", 14,
                r(30000, 5000, 120000), "milliseconds", O_H_A);
        b.i("postgres.lock_timeout_ms", 14,
                r(5000, 1000, 30000), "milliseconds", O_H_A);
        b.i("postgres.idle_in_transaction_timeout_ms", 14,
                r(60000, 10000, 300000), "milliseconds", O_H_A);
        b.i("host.cpu.temp_warn_c", 14, r(85, 70, 95), "C", O_H_A);
        b.i("logs.retention_days", 14, r(14, 7, 90), "days", O_H_A);
        b.i("traces.sampling_rate_pct", 14, r(10, 1, 100), "percent", OP_H_A);
        b.i("checkpoint.retention_days", 14, r(30, 7, 90), "days", O_H_A);
        b.i("checkpoint.retention_min_runs", 14,
                r(3, 1, 20), "successful runs per job", O_H_P);
        b.i("checkpoint.hysteresis_minutes", 14,
                r(10, 10, 10), "minutes", OA_R_S);
        b.i("aegis.lessons_cache.ttl_minutes", 14,
                r(15, 1, 60), "minutes", OP_H_A);
        b.i("gates.mutation.min_score", 15, r(90, 80, 100), "percent", OA_H_A);
        b.i("process.ownership_expiry_days", 17, r(7, 1, 30), "days", O_H_P);
        b.i("knowledge.temporal.decay_half_life_days", 21,
                r(90, 14, 365), "days", O_H_P);
        b.i("search_model.mcts.max_rollouts", 21,
                r(500, 50, 5000), "rollouts", O_H_P);
        b.i("search_model.synthetic.retire_after_real_days", 21,
                r(90, 30, 365), "days", O_H_P);
        b.flag("search_model.world_model_mcts", 21);
        b.flag("search_model.synthetic_cold_start", 21);
    }

    private static void addPart22(SettingBuilder b) {
        b.i("retry.max_attempts", 22, r(5, 1, 10), "attempts", O_H_P);
        b.custom("retry.delays_seconds", 22,
                new IntListVal(List.of(5, 15, 45, 120)),
                new IntListRange(0, 9, 1, 3600, false),
                new Meta("seconds", O_H_P));
        b.i("retry.jitter_pct", 22, r(20, 0, 50), "percent", O_H_P);
        b.i("scheduler.share.live_sync_pct", 22,
                r(35, 5, 70), "percent of worker time", O_H_P);
        b.i("scheduler.share.interactive_pct", 22,
                r(25, 5, 70), "percent of worker time", O_H_P);
        b.i("scheduler.share.backfill_pct", 22,
                r(15, 5, 70), "percent of worker time", O_H_P);
        b.i("scheduler.share.training_pct", 22,
                r(15, 5, 70), "percent of worker time", O_H_P);
        b.i("scheduler.share.maintenance_pct", 22,
                r(10, 5, 70), "percent of worker time", O_H_P);
    }

    private static void addParts23To26(SettingBuilder b) {
        b.custom("weekend.window_start", 23,
                new WeekendTimeVal(WeekendTime.parse("Saturday 22:00")),
                new WeekendTimeRange(
                        WeekendTime.parse("Saturday 18:00"),
                        WeekendTime.parse("Saturday 22:00")),
                new Meta("local wall time", O_H_P));
        b.custom("weekend.window_end", 23,
                new WeekendTimeVal(WeekendTime.parse("Sunday 23:59")),
                new WeekendTimeRange(
                        WeekendTime.parse("Saturday 22:00"),
                        WeekendTime.parse("Monday 04:00")),
                new Meta("local wall time", O_H_A));
        b.i("aegis.episodic.retention_days", 23,
                r(365, 30, 730), "days", O_H_A);
        b.i("aegis.healing.audit_retention_days", 23,
                r(365, 90, 730), "days", O_H_A);
        b.flag("aegis.episodic_memory", 23);
        b.flag("aegis.self_healing_loop", 23);
        b.i("events.completed_retention_days", 25, r(30, 7, 90), "days", O_H_A);
        b.i("events.resubmit_after_seconds", 25,
                r(60, 15, 600), "seconds", OP_H_A);
        b.i("lifecycle.shutdown_timeout_seconds", 25,
                r(30, 10, 120), "seconds", O_R_A);
        b.i("idempotency.record_retention_days", 26,
                r(30, 7, 90), "days", O_H_A);
        b.i("lease.claim_batch", 26, r(1, 1, 10), "rows", OP_H_A);
        b.i("lease.duration_seconds", 26, r(60, 30, 300), "seconds", OP_H_A);
        b.i("lease.heartbeat_seconds", 26, r(20, 5, 100), "seconds", OP_H_A);
        b.i("pagination.default_size", 26, r(100, 10, 250), "rows", OP_H_A);
        b.i("pagination.max_size", 26, r(1000, 100, 5000), "rows", O_H_A);
        b.i("temporal.continue_as_new_batch", 26,
                r(500, 100, 2000), "items", O_H_A);
    }

    private static void addParts28To34(SettingBuilder b) {
        b.i("integration.http.connect_timeout_ms", 28,
                r(3000, 500, 15000), "milliseconds", OP_H_P);
        b.i("integration.http.read_timeout_ms", 28,
                r(15000, 1000, 60000), "milliseconds", OP_H_P);
        b.i("integration.model.read_timeout_ms", 28,
                r(30000, 5000, 60000), "milliseconds", O_H_P);
        b.i("integration.opa.timeout_ms", 28,
                r(1000, 200, 5000), "milliseconds", O_H_P);
        b.i("integration.crawl.page_timeout_ms", 28,
                r(20000, 5000, 60000), "milliseconds", OP_H_P);
        b.i("integration.cb.sliding_window_size", 28,
                r(20, 5, 100), "calls", OP_H_P);
        b.i("integration.cb.failure_rate_pct", 28,
                r(50, 10, 90), "percent", OP_H_P);
        b.i("integration.cb.wait_open_seconds", 28,
                r(60, 10, 600), "seconds", OP_H_P);
        b.i("integration.cb.half_open_calls", 28,
                r(3, 1, 20), "calls", OP_H_P);
        b.dec("resources.cap_gb", 34, d("13.0", "8.0", "64.0"), "GB", OA_R_A);
        b.dec("resources.proof_headroom_gb", 34,
                d("0.25", "0.25", "2.0"), "GB", OA_R_A);
        b.dec("resources.day_job_ceiling_gb", 34,
                d("1.5", "0.5", "4.0"), "GB", OA_R_A);
        b.dec("resources.heavy_job_ceiling_gb", 34,
                d("3.0", "1.5", "8.0"), "GB", OA_R_A);
        b.dec("resources.test_stage_ceiling_gb", 34,
                d("2.4", "1.0", "6.0"), "GB", OA_R_A);
        b.i("scheduler.admission_headroom_pct", 34,
                r(10, 5, 25), "percent", O_H_A);
        b.bool("resources.agent_active_pause_extra_jobs", 34, true, O_H_A);
    }
}
