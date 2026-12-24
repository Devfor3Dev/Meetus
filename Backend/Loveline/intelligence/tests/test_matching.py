import unittest
from dataclasses import replace
from datetime import date

import numpy as np

from intelligence import metrics
from intelligence.bandit import Arm, order_by_thompson, sample
from intelligence.eligibility import Preferences, Profile, age_on, mutually_eligible
from intelligence.ranking import (
    AffinityWeights, Person, exposure_multiplier, jaccard, rank, score_candidate, wilson_lower_bound,
)
from intelligence.rerank import mmr
from intelligence.vectors import ExactIndex, cosine, from_bytes, taste_vector, to_bytes, unit


def v(*xs):
    return np.array(xs, dtype=np.float32)


class VectorTests(unittest.TestCase):
    def test_zero_vector_is_refused(self):
        with self.assertRaises(ValueError):
            unit(v(0, 0))

    def test_taste_moves_toward_likes_and_away_from_passes(self):
        own = v(1, 0, 0)
        taste = taste_vector(own, liked=[v(0, 1, 0)], passed=[v(0, 0, 1)])
        self.assertGreater(cosine(taste, v(0, 1, 0)), cosine(own, v(0, 1, 0)))
        self.assertLess(cosine(taste, v(0, 0, 1)), 0)

    def test_taste_falls_back_to_own_when_cancelled(self):
        own = v(1, 0)
        out = taste_vector(own, liked=[], passed=[v(1, 0)], alpha=1.0, gamma=1.0)
        self.assertTrue(np.allclose(out, own))

    def test_index_returns_nearest_and_respects_exclusion(self):
        idx = ExactIndex([10, 20, 30], np.stack([v(1, 0), v(0.9, 0.1), v(0, 1)]))
        self.assertEqual([i for i, _ in idx.search(v(1, 0), 2)], [10, 20])
        self.assertEqual([i for i, _ in idx.search(v(1, 0), 2, exclude=frozenset({10}))], [20, 30])

    def test_index_k_larger_than_available(self):
        idx = ExactIndex([1, 2], np.stack([v(1, 0), v(0, 1)]))
        self.assertEqual(len(idx.search(v(1, 1), 10)), 2)
        self.assertEqual(idx.search(v(1, 1), 5, exclude=frozenset({1, 2})), [])

    def test_index_validation(self):
        with self.assertRaises(ValueError):
            ExactIndex([1], np.stack([v(1, 0), v(0, 1)]))
        with self.assertRaises(ValueError):
            ExactIndex([1], np.stack([v(0, 0)]))
        with self.assertRaises(ValueError):
            ExactIndex([1], np.stack([v(1, 0)])).search(v(1, 0), 0)

    def test_bytes_roundtrip_and_dimension_check(self):
        x = v(0.25, -1.5, 3.0)
        self.assertTrue(np.array_equal(from_bytes(to_bytes(x), 3), x))
        with self.assertRaises(ValueError):
            from_bytes(to_bytes(x), 4)


class BanditTests(unittest.TestCase):
    def test_arm_validation(self):
        with self.assertRaises(ValueError):
            Arm(5, 3)
        with self.assertRaises(ValueError):
            Arm(-1, 3)

    def test_strong_arm_usually_first(self):
        rng = np.random.default_rng(42)
        arms = [Arm(5, 100), Arm(60, 100), Arm(20, 100)]
        firsts = [order_by_thompson(arms, rng)[0] for _ in range(300)]
        self.assertGreater(firsts.count(1), 280)

    def test_unknown_arm_still_gets_explored(self):
        rng = np.random.default_rng(1)
        arms = [Arm(30, 100), Arm(0, 0)]
        firsts = [order_by_thompson(arms, rng)[0] for _ in range(500)]
        self.assertGreater(firsts.count(1), 50)

    def test_bad_prior(self):
        with self.assertRaises(ValueError):
            sample(Arm(0, 0), np.random.default_rng(0), prior=(0.0, 1.0))


class RankingTests(unittest.TestCase):
    def test_wilson_penalizes_small_samples(self):
        self.assertLess(wilson_lower_bound(3, 3), wilson_lower_bound(60, 100))
        self.assertEqual(wilson_lower_bound(0, 0), 0.0)
        with self.assertRaises(ValueError):
            wilson_lower_bound(4, 3)

    def test_exposure_multiplier_bounds_and_direction(self):
        self.assertEqual(exposure_multiplier(0, 1_000_000), 2.0)
        self.assertEqual(exposure_multiplier(10**9, 50), 0.5)
        self.assertGreater(exposure_multiplier(5, 50), exposure_multiplier(500, 50))
        with self.assertRaises(ValueError):
            exposure_multiplier(-1, 50)

    def test_jaccard(self):
        self.assertEqual(jaccard(frozenset(), frozenset()), 0.0)
        self.assertAlmostEqual(jaccard(frozenset("ab"), frozenset("bc")), 1 / 3)

    def person(self, uid, vec, taste=None, views=100, likes=30, interests=()):
        vec = unit(np.array(vec, dtype=np.float32))
        return Person(uid, vec, unit(np.array(taste, dtype=np.float32)) if taste else vec,
                      frozenset(interests), None, likes, views)

    def test_similar_and_reciprocal_candidate_ranks_first(self):
        viewer = self.person(1, [1, 0, 0], interests={"foot", "ciné"})
        good = self.person(2, [0.95, 0.1, 0], taste=[1, 0, 0], interests={"foot"})
        far = self.person(3, [0, 1, 0], taste=[0, 1, 0])
        out = rank(viewer, [far, good], 2, np.random.default_rng(0), mmr_lambda=None)
        self.assertEqual(out[0].user_id, 2)

    def test_boosted_candidate_receives_configured_score_multiplier(self):
        viewer = self.person(1, [1, 0, 0])
        candidate = self.person(2, [0.9, 0.1, 0])
        boosted = replace(candidate, boosted=True)
        normal_score = score_candidate(viewer, candidate, AffinityWeights(), np.random.default_rng(0)).score
        boosted_score = score_candidate(viewer, boosted, AffinityWeights(), np.random.default_rng(0)).score
        self.assertAlmostEqual(boosted_score, normal_score * 3)

    def test_one_sided_interest_is_penalized(self):
        viewer = self.person(1, [1, 0, 0])
        mutual = self.person(2, [1, 0.05, 0], taste=[1, 0, 0])
        snob = self.person(3, [1, 0.05, 0], taste=[-1, 0, 0])
        out = rank(viewer, [snob, mutual], 2, np.random.default_rng(0), mmr_lambda=None)
        self.assertEqual([s.user_id for s in out], [2, 3])

    def test_deterministic_with_same_seed(self):
        viewer = self.person(1, [1, 0, 0])
        cands = [self.person(i, [1, i / 10, 0], views=5, likes=1) for i in range(2, 12)]
        a = rank(viewer, cands, 5, np.random.default_rng(7))
        b = rank(viewer, cands, 5, np.random.default_rng(7))
        self.assertEqual([s.user_id for s in a], [s.user_id for s in b])

    def test_inconsistent_counters_do_not_break_the_feed(self):
        viewer = self.person(1, [1, 0, 0])
        legacy = self.person(2, [1, 0.1, 0], views=0, likes=12)
        out = rank(viewer, [legacy], 1, np.random.default_rng(0))
        self.assertEqual([s.user_id for s in out], [2])

    def test_k_validation_and_empty_pool(self):
        viewer = self.person(1, [1, 0, 0])
        with self.assertRaises(ValueError):
            rank(viewer, [], 0, np.random.default_rng(0))
        self.assertEqual(rank(viewer, [], 3, np.random.default_rng(0)), [])

    def test_never_returns_more_than_k(self):
        viewer = self.person(1, [1, 0, 0])
        cands = [self.person(i, [1, i / 10, 0]) for i in range(2, 30)]
        self.assertEqual(len(rank(viewer, cands, 4, np.random.default_rng(0))), 4)


class RerankTests(unittest.TestCase):
    def test_lambda_one_keeps_raw_order(self):
        vecs = np.stack([v(1, 0), v(1, 0.01), v(0, 1)])
        self.assertEqual(mmr([0.9, 0.8, 0.1], vecs, 3, lam=1.0), [0, 1, 2])

    def test_low_lambda_prefers_variety(self):
        vecs = np.stack([v(1, 0), v(1, 0.001), v(0, 1)])
        self.assertEqual(mmr([0.9, 0.85, 0.5], vecs, 2, lam=0.5), [0, 2])

    def test_third_pick_avoids_near_duplicate_of_second(self):
        vecs = np.stack([v(1, 0), v(0, 1), v(0.01, 1), v(-1, -1)])
        self.assertEqual(mmr([1.0, 0.9, 0.89, 0.6], vecs, 3, lam=0.5), [0, 1, 3])

    def test_edge_cases(self):
        self.assertEqual(mmr([], np.empty((0, 2)), 3), [])
        self.assertEqual(mmr([1.0], np.stack([v(1, 0)]), 5), [0])
        with self.assertRaises(ValueError):
            mmr([1.0], np.stack([v(1, 0)]), 1, lam=2.0)
        with self.assertRaises(ValueError):
            mmr([1.0, 1.0], np.stack([v(1, 0)]), 1)
        self.assertEqual(sorted(mmr([0.5, 0.5, 0.5], np.stack([v(1, 0), v(0, 1), v(1, 1)]), 3)), [0, 1, 2])


class MetricsTests(unittest.TestCase):
    def test_ndcg_and_recall(self):
        self.assertEqual(metrics.ndcg_at_k([1, 2, 3], {1, 2}, 3), 1.0)
        self.assertLess(metrics.ndcg_at_k([9, 1, 2], {1, 2}, 3), 1.0)
        self.assertEqual(metrics.ndcg_at_k([1], set(), 3), 0.0)
        self.assertEqual(metrics.recall_at_k([1, 2, 3], {2, 9}, 3), 0.5)

    def test_gini(self):
        self.assertAlmostEqual(metrics.gini([5, 5, 5, 5]), 0.0)
        self.assertGreater(metrics.gini([0, 0, 0, 100]), 0.7)
        self.assertEqual(metrics.gini([]), 0.0)
        self.assertEqual(metrics.gini([0, 0]), 0.0)
        with self.assertRaises(ValueError):
            metrics.gini([-1, 2])


class EligibilityTests(unittest.TestCase):
    def test_age_on_birthday_boundaries(self):
        self.assertEqual(age_on(date(2004, 5, 20), date(2026, 5, 20)), 22)
        self.assertEqual(age_on(date(2004, 5, 21), date(2026, 5, 20)), 21)
        self.assertEqual(age_on(date(2004, 2, 29), date(2026, 2, 28)), 21)
        self.assertEqual(age_on(date(2004, 2, 29), date(2026, 3, 1)), 22)

    def profile(self, uid, gender, age, wants, lo=18, hi=30):
        return Profile(uid, gender, age, Preferences(frozenset(wants), lo, hi))

    def test_mutual_only(self):
        a = self.profile(1, "f", 21, {"m"})
        b = self.profile(2, "m", 23, {"f"})
        c = self.profile(3, "m", 23, {"m"})
        self.assertTrue(mutually_eligible(a, b))
        self.assertFalse(mutually_eligible(a, c))

    def test_age_window_both_ways_and_self(self):
        a = self.profile(1, "f", 21, {"m"}, 20, 25)
        b = self.profile(2, "m", 30, {"f"}, 18, 40)
        self.assertFalse(mutually_eligible(a, b))
        self.assertFalse(mutually_eligible(a, a))

    def test_invalid_preferences(self):
        with self.assertRaises(ValueError):
            Preferences(frozenset({"f"}), 30, 20)


if __name__ == "__main__":
    unittest.main()


class ReservoirTests(unittest.TestCase):
    def test_short_stream_returns_everything(self):
        from intelligence.audit import reservoir_sample
        self.assertEqual(sorted(reservoir_sample(iter(range(3)), 10, np.random.default_rng(0))), [0, 1, 2])

    def test_size_and_uniformity(self):
        from intelligence.audit import reservoir_sample
        rng = np.random.default_rng(3)
        counts = np.zeros(20)
        for _ in range(4000):
            sample = reservoir_sample(iter(range(20)), 5, rng)
            self.assertEqual(len(sample), 5)
            self.assertEqual(len(set(sample)), 5)
            for x in sample:
                counts[x] += 1
        expected = 4000 * 5 / 20
        self.assertTrue(np.all(np.abs(counts - expected) < 0.12 * expected), counts)

    def test_invalid_k(self):
        from intelligence.audit import reservoir_sample
        with self.assertRaises(ValueError):
            reservoir_sample([1], 0, np.random.default_rng(0))
