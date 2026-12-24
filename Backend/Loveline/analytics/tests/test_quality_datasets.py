import unittest
from datetime import datetime, timedelta, timezone

import numpy as np

from analytics import datasets, quality
from intelligence.ranking import FEATURES_VERSION, AffinityWeights, Person, rank
from intelligence.training import SwipeRow

T0 = datetime(2026, 12, 1, 8, tzinfo=timezone.utc)
GOOD = {"v": FEATURES_VERSION, "cosine": 0.4, "cosine_reverse": 0.3, "interests": 0.2, "same_filiere": True,
        "views": 5, "likes_received": 2, "exposure": 1.0, "popularity": 0.4}


def row(i, **kw):
    base = dict(id=i, position=0, policy="ranked", propensity=None, features=dict(GOOD), shown_at=T0, decision="like", decided_at=T0 + timedelta(seconds=5))
    base.update(kw)
    return quality.ImpressionCheckRow(**base)


class ImpressionCheckTests(unittest.TestCase):
    def names(self, rows):
        return {i.check for i in quality.check_impressions(rows)}

    def test_clean_rows_pass(self):
        self.assertEqual(quality.check_impressions([row(1), row(2, policy="explore", propensity=0.001)]), [])

    def test_missing_or_non_finite_features(self):
        bad = dict(GOOD)
        del bad["cosine"]
        self.assertIn("impression_features_invalid", self.names([row(1, features=bad)]))
        self.assertIn("impression_features_invalid", self.names([row(1, features={**GOOD, "cosine": float("nan")})]))
        self.assertIn("impression_features_invalid", self.names([row(1, features={})]))

    def test_features_version_mismatch(self):
        self.assertIn("impression_features_version", self.names([row(1, features={**GOOD, "v": 99})]))

    def test_propensity_range_and_explore_requirement(self):
        self.assertIn("impression_propensity_out_of_range", self.names([row(1, propensity=0.0)]))
        self.assertIn("impression_propensity_out_of_range", self.names([row(1, propensity=1.5)]))
        self.assertIn("explore_without_propensity", self.names([row(1, policy="explore")]))
        self.assertEqual(quality.check_impressions([row(1, propensity=1.0)]), [])

    def test_decision_timing_and_consistency(self):
        self.assertIn("decision_before_impression", self.names([row(1, decided_at=T0 - timedelta(seconds=1))]))
        self.assertIn("decision_inconsistent", self.names([row(1, decision="peut-être")]))
        self.assertIn("decision_inconsistent", self.names([row(1, decision="like", decided_at=None)]))
        self.assertEqual(quality.check_impressions([row(1, decision="", decided_at=None)]), [])

    def test_serving_features_satisfy_the_quality_contract(self):
        """Ce que le classement journalise doit passer les contrôles et l'entraînement : sinon tout le pipeline est creux."""
        rng = np.random.default_rng(3)
        mk = lambda uid: Person(uid, rng.normal(size=16).astype("float32"), rng.normal(size=16).astype("float32"),
                                frozenset({"a", "b"}), uid % 3, int(rng.integers(0, 20)), int(rng.integers(0, 60)))
        viewer, pool = mk(0), [mk(i) for i in range(1, 40)]
        scored = rank(viewer, pool, 10, rng, AffinityWeights())
        rows = [row(i, features=s.features.as_dict(), propensity=None) for i, s in enumerate(scored)]
        self.assertEqual(quality.check_impressions(rows), [])
        for s in scored:
            self.assertEqual(set(quality.FEATURE_KEYS) - set(s.features.as_dict()), set())


class OtherChecksTests(unittest.TestCase):
    def test_duplicate_ids(self):
        self.assertEqual(quality.check_duplicate_ids([1, 2, 3]), [])
        self.assertEqual(quality.check_duplicate_ids([1, 2, 2, 2])[0].count, 2)

    def test_counter_drift_reports_and_corrects(self):
        issues, fixes = quality.check_counter_drift({1: (10, 2), 2: (5, 1)}, {1: (10, 2), 2: (7, 1), 3: (4, 0)})
        self.assertEqual(fixes, {2: (7, 1), 3: (4, 0)})
        self.assertEqual(issues[0].check, "counter_drift")
        self.assertEqual(quality.check_counter_drift({1: (1, 1)}, {1: (1, 1)}), ([], {}))

    def test_event_lag(self):
        self.assertEqual(quality.check_event_lag([10.0] * 10), [])  # trop peu de points pour conclure
        self.assertEqual(quality.check_event_lag([60.0] * 100), [])
        self.assertEqual(quality.check_event_lag([3 * 86400.0] * 100)[0].check, "event_lag_high")

    def test_freshness(self):
        now = T0
        self.assertEqual(quality.check_freshness(now - timedelta(hours=1), now), [])
        self.assertEqual(quality.check_freshness(now - timedelta(hours=9), now)[0].check, "events_stale")
        self.assertEqual(quality.check_freshness(None, now)[0].check, "no_events")

    def test_label_balance(self):
        self.assertEqual(quality.check_label_balance(5, 50), [])  # trop peu pour juger
        self.assertEqual(quality.check_label_balance(40, 100), [])
        self.assertEqual(quality.check_label_balance(0, 500)[0].severity, "error")
        self.assertEqual(quality.check_label_balance(499, 500)[0].check, "label_rate_extreme")

    def test_errors_sort_first_and_are_detected(self):
        a, b = quality.Issue("b_warn", "warning", 1), quality.Issue("a_err", "error", 1)
        ordered = quality.run_checks([a], [b])
        self.assertEqual([i.check for i in ordered], ["a_err", "b_warn"])
        self.assertTrue(quality.has_errors(ordered))
        self.assertFalse(quality.has_errors([a]))


def trow(i, minutes, liked, policy="ranked", **feat):
    return datasets.TrainingRow(i, 1, 2, T0 + timedelta(minutes=minutes), policy, 0.01 if policy == "explore" else None, 0, {**GOOD, **feat}, liked)


class DatasetTests(unittest.TestCase):
    def test_clean_drops_unusable_rows_and_sorts_by_time(self):
        rows = [trow(2, 5, True), trow(1, 1, False), datasets.TrainingRow(3, 1, 2, T0, "ranked", None, 0, {"v": 0}, True)]
        kept, dropped = datasets.clean(rows)
        self.assertEqual([r.impression_id for r in kept], [1, 2])
        self.assertEqual(dropped, 1)

    def test_time_split_is_chronological_and_never_splits_a_single_instant(self):
        rows = [trow(i, i // 2, i % 2 == 0) for i in range(100)]  # deux lignes par minute
        train, valid = datasets.time_split(rows, 0.2)
        self.assertLess(max(r.shown_at for r in train), min(r.shown_at for r in valid))
        self.assertEqual(len(train) + len(valid), 100)
        self.assertAlmostEqual(len(valid) / 100, 0.2, delta=0.05)

    def test_time_split_arguments(self):
        for bad in (0.0, 1.0, -1):
            with self.assertRaises(ValueError):
                datasets.time_split([trow(1, 0, True)], bad)
        self.assertEqual(datasets.time_split([trow(1, 0, True)], 0.2), ([trow(1, 0, True)], []))

    def test_swipe_rows_use_logged_features_not_recomputed_ones(self):
        out = datasets.to_swipe_rows([trow(1, 0, True, cosine=0.77, interests=0.5, same_filiere=False)])
        self.assertEqual(out, [SwipeRow(0.77, 0.5, False, True)])

    def test_unbiased_keeps_only_random_slots(self):
        rows = [trow(1, 0, True), trow(2, 1, False, policy="explore"), trow(3, 2, True, policy="resurface")]
        self.assertEqual([r.impression_id for r in datasets.unbiased(rows)], [2])

    def test_frame_and_manifest_are_deterministic(self):
        rows = [trow(i, i, i % 2 == 0, policy="explore" if i % 5 == 0 else "ranked") for i in range(50)]
        f1, f2 = datasets.to_frame(rows), datasets.to_frame(list(reversed(rows)))
        m1, m2 = datasets.manifest(f1), datasets.manifest(f2)
        self.assertEqual(m1["sha256"], m2["sha256"])  # même contenu, même empreinte, quel que soit l'ordre
        self.assertEqual((m1["rows"], m1["explore_rows"]), (50, 10))
        self.assertAlmostEqual(m1["positive_rate"], 0.5)
        self.assertEqual(list(f1.columns)[-1], "label")
        changed = datasets.manifest(datasets.to_frame(rows[:-1]))
        self.assertNotEqual(changed["sha256"], m1["sha256"])

    def test_empty_manifest(self):
        m = datasets.manifest(datasets.to_frame([]))
        self.assertEqual((m["rows"], m["positive_rate"], m["from"]), (0, None, None))

    def test_write_falls_back_or_uses_parquet(self):
        import os, tempfile
        frame = datasets.to_frame([trow(1, 0, True)])
        with tempfile.TemporaryDirectory() as d:
            path = datasets.write(frame, os.path.join(d, "x"))
            self.assertTrue(os.path.exists(path))
            self.assertTrue(path.endswith((".parquet", ".csv.gz")))


if __name__ == "__main__":
    unittest.main()
