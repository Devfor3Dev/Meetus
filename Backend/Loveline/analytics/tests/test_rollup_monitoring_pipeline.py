import unittest
from datetime import date, datetime, timedelta, timezone

from analytics import monitoring, pipeline, rollup

D1, D2 = date(2026, 12, 1), date(2026, 12, 2)
NOW = datetime(2026, 12, 2, 12, tzinfo=timezone.utc)


class RollupTests(unittest.TestCase):
    def test_counts_by_profile_and_day(self):
        imps = [rollup.ImpressionRow(1, D1, "like"), rollup.ImpressionRow(1, D1, "dislike"), rollup.ImpressionRow(1, D1, ""),
                rollup.ImpressionRow(1, D2, "like"), rollup.ImpressionRow(2, D1, "dislike")]
        evs = [rollup.EventRow(1, D1, "video_play"), rollup.EventRow(1, D1, "video_complete", 12000), rollup.EventRow(2, D1, "photo_view", 800)]
        out = rollup.aggregate(imps, evs)
        self.assertEqual(out[(1, D1)].as_dict(), {"impressions": 3, "likes": 1, "passes": 1, "video_plays": 1, "video_completes": 1, "dwell_ms_total": 12000})
        self.assertEqual(out[(1, D2)].likes, 1)
        self.assertEqual(out[(2, D1)].dwell_ms_total, 800)

    def test_idempotent_and_order_independent(self):
        imps = [rollup.ImpressionRow(i % 3, D1, ("like", "dislike", "")[i % 3]) for i in range(30)]
        a = rollup.aggregate(imps, [])
        b = rollup.aggregate(reversed(imps), [])
        self.assertEqual({k: v.as_dict() for k, v in a.items()}, {k: v.as_dict() for k, v in b.items()})

    def test_events_without_impressions_still_count(self):
        out = rollup.aggregate([], [rollup.EventRow(9, D1, "video_play")])
        self.assertEqual(out[(9, D1)].video_plays, 1)

    def test_negative_dwell_is_ignored(self):
        self.assertEqual(rollup.aggregate([], [rollup.EventRow(1, D1, "photo_view", -5)])[(1, D1)].dwell_ms_total, 0)


class MonitoringTests(unittest.TestCase):
    def test_gini_extremes(self):
        self.assertAlmostEqual(monitoring.exposure_gini({i: 10 for i in range(20)}), 0.0)
        self.assertGreater(monitoring.exposure_gini({**{i: 1 for i in range(19)}, 99: 1000}), 0.9)

    def test_top_decile_share(self):
        views = {i: 10 for i in range(10)}
        self.assertAlmostEqual(monitoring.top_decile_share(views, {i: i for i in range(10)}), 0.1)
        views[9] = 910
        self.assertAlmostEqual(monitoring.top_decile_share(views, {i: i for i in range(10)}), 910 / 1000)
        self.assertEqual(monitoring.top_decile_share({}, {}), 0.0)

    def test_starved_profiles(self):
        since = {1: NOW - timedelta(hours=72), 2: NOW - timedelta(hours=72), 3: NOW - timedelta(hours=5), 4: NOW - timedelta(hours=72)}
        first = {1: None, 2: NOW - timedelta(hours=60), 3: None}
        self.assertEqual(monitoring.starved_profiles(since, first, NOW), [1, 4])

    def test_rates_and_median(self):
        self.assertEqual(monitoring.rate(1, 0), 0.0)
        self.assertEqual(monitoring.rate(1, 4), 0.25)
        self.assertEqual(monitoring.decision_lag_median([3, 1, 2]), 2)
        self.assertEqual(monitoring.decision_lag_median([1, 2, 3, 4]), 2.5)
        self.assertEqual(monitoring.decision_lag_median([]), 0.0)


class PipelineTests(unittest.TestCase):
    def clock(self):
        t = [0.0]
        def tick():
            t[0] += 1.0
            return t[0]
        return tick

    def test_all_ok(self):
        stages = [pipeline.Stage("a", lambda c: {"n": 1}), pipeline.Stage("b", lambda c: None)]
        res = pipeline.run_stages(stages, {}, self.clock())
        self.assertEqual([r.status for r in res], ["ok", "ok"])
        self.assertEqual(res[0].details, {"n": 1})
        self.assertEqual(pipeline.overall_status(res), "ok")

    def test_a_failure_does_not_stop_the_next_stages(self):
        def boom(_):
            raise RuntimeError("panne")
        res = pipeline.run_stages([pipeline.Stage("a", boom), pipeline.Stage("b", lambda c: {})], {}, self.clock())
        self.assertEqual([r.status for r in res], ["failed", "ok"])
        self.assertIn("panne", res[0].error)
        self.assertEqual(pipeline.overall_status(res), "partial")

    def test_a_critical_failure_skips_the_rest(self):
        def boom(_):
            raise ValueError("x")
        res = pipeline.run_stages([pipeline.Stage("a", boom, critical=True), pipeline.Stage("b", lambda c: {})], {}, self.clock())
        self.assertEqual([r.status for r in res], ["failed", "skipped"])

    def test_everything_failing_is_failed(self):
        def boom(_):
            raise ValueError("x")
        res = pipeline.run_stages([pipeline.Stage("a", boom)], {}, self.clock())
        self.assertEqual(pipeline.overall_status(res), "failed")

    def test_context_is_shared_between_stages(self):
        def first(c):
            c["x"] = 5
        seen = []
        pipeline.run_stages([pipeline.Stage("a", first), pipeline.Stage("b", lambda c: seen.append(c["x"]))], {}, self.clock())
        self.assertEqual(seen, [5])

    def test_durations_are_recorded(self):
        res = pipeline.run_stages([pipeline.Stage("a", lambda c: {})], {}, self.clock())
        self.assertEqual(res[0].seconds, 1.0)
        self.assertEqual(res[0].as_dict()["seconds"], 1.0)


if __name__ == "__main__":
    unittest.main()
