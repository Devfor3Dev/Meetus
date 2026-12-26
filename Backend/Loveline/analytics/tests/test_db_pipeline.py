"""Pipeline avec la base. À lancer avec `python manage.py test analytics`."""
from datetime import timedelta

from django.contrib.auth import get_user_model
from django.test import TestCase, override_settings
from django.utils import timezone

from analytics import services, stages
from analytics.models import Event, MetricSnapshot, PipelineRun, ProfileDailyStats
from feed.models import Impression, ProfileStats

User = get_user_model()
GOOD = {"v": 1, "cosine": 0.2, "cosine_reverse": 0.1, "interests": 0.3, "same_filiere": False, "views": 1, "likes_received": 0, "exposure": 1.0, "popularity": 0.3}


class PipelineTests(TestCase):
    def setUp(self):
        self.v = User.objects.create_user(username="v", password="x" * 12, gender="F", age=22, profile_complete=True)
        self.s = User.objects.create_user(username="s", password="x" * 12, gender="M", age=23, profile_complete=True)

    def impression(self, decision="", **kw):
        values = {
            "request_id": "00000000-0000-0000-0000-000000000001",
            "viewer": self.v,
            "shown": self.s,
            "position": 0,
            "policy": "ranked",
            "algo_version": "hand-v1",
            "features": GOOD,
            "decision": decision,
            "decided_at": timezone.now() if decision else None,
        }
        values.update(kw)
        return Impression.objects.create(**values)

    def test_reconcile_repairs_drifted_counters(self):
        self.impression("like"); self.impression("dislike")
        ProfileStats.objects.create(user=self.s, views=99, likes_received=0)
        result = stages.reconcile_counters({})
        self.assertEqual(result["corrected"], 1)
        stats = ProfileStats.objects.get(user=self.s)
        self.assertEqual((stats.views, stats.likes_received), (2, 1))

    def test_rollup_is_idempotent(self):
        self.impression("like"); self.impression("dislike")
        stages.daily_rollup({}); stages.daily_rollup({})
        row = ProfileDailyStats.objects.get(shown=self.s, day=timezone.now().date())
        self.assertEqual((row.impressions, row.likes, row.passes), (2, 1, 1))

    def test_quality_flags_broken_impressions(self):
        self.impression("like", features={})
        ctx = {}
        stages.quality_checks(ctx)
        self.assertIn("impression_features_invalid", {i.check for i in ctx["issues"]})

    def test_retention_purges_old_events_only(self):
        old = timezone.now() - timedelta(days=400)
        Event.objects.create(event_id="11111111-1111-1111-1111-111111111111", user=self.v, type="session_start", occurred_at=old, received_at=old)
        Event.objects.create(event_id="22222222-2222-2222-2222-222222222222", user=self.v, type="session_start", occurred_at=timezone.now())
        self.assertEqual(stages.retention({})["deleted"], 1)
        self.assertEqual(Event.objects.count(), 1)

    def test_metrics_are_written_once_per_day(self):
        self.impression("like")
        stages.metrics_snapshot({}); stages.metrics_snapshot({})
        self.assertEqual(MetricSnapshot.objects.filter(name="like_rate_7d").count(), 1)

    def test_nightly_run_is_traced(self):
        run = services.run_pipeline("nightly")
        self.assertEqual(PipelineRun.objects.count(), 1)
        self.assertEqual([s["name"] for s in run.stages], [s.name for s in stages.NIGHTLY])
        self.assertIsNotNone(run.finished_at)

    def test_unknown_pipeline_is_refused(self):
        with self.assertRaises(ValueError):
            services.run_pipeline("minuit")

    def test_training_is_suspended_when_quality_has_errors(self):
        from analytics.quality import Issue

        result = stages.train_affinity({"issues": [Issue("x", "error", 1)]})
        self.assertIn("skipped", result)
