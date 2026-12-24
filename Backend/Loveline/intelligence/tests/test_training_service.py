import unittest
from datetime import datetime, timedelta, timezone

import numpy as np

from analytics import datasets
from intelligence import training, training_service, vectors
from intelligence.ranking import FEATURES_VERSION, AffinityWeights

T0 = datetime(2026, 11, 1, tzinfo=timezone.utc)


def synthetic(n, seed=0, true=AffinityWeights(bias=-1.0, cosine=3.0, interests=2.0, filiere=0.8), noise=False, explore_every=4):
    rng = np.random.default_rng(seed)
    rows = []
    for i in range(n):
        cos, inter, same = float(rng.uniform(-1, 1)), float(rng.uniform(0, 1)), bool(rng.random() < 0.3)
        p = 1 / (1 + np.exp(-(true.bias + true.cosine * cos + true.interests * inter + true.filiere * same)))
        liked = bool(rng.random() < (0.5 if noise else p))
        feats = {"v": FEATURES_VERSION, "cosine": cos, "cosine_reverse": 0.0, "interests": inter, "same_filiere": same,
                 "views": 3, "likes_received": 1, "exposure": 1.0, "popularity": 0.3}
        rows.append(datasets.TrainingRow(i, 1, 2, T0 + timedelta(minutes=i), "explore" if i % explore_every == 0 else "ranked",
                                         0.01 if i % explore_every == 0 else None, 0, feats, liked))
    return rows


class DecideTests(unittest.TestCase):
    def test_learns_the_signal_and_replaces_a_poor_hand_tuned_model(self):
        poor = AffinityWeights(bias=0.0, cosine=-0.5, interests=0.0, filiere=0.0)  # proximité lue à l'envers
        out = training_service.decide(synthetic(6000, explore_every=2), poor)
        self.assertTrue(out.promote, out.reason)
        self.assertGreater(out.challenger.auc, out.champion.auc)
        self.assertAlmostEqual(out.weights.cosine, 3.0, delta=0.6)
        self.assertGreater(out.weights.interests, out.weights.filiere)

    def test_does_not_replace_a_model_that_is_already_right(self):
        truth = AffinityWeights(bias=-1.0, cosine=3.0, interests=2.0, filiere=0.8)
        out = training_service.decide(synthetic(6000, seed=1, explore_every=2), truth)
        self.assertFalse(out.promote)  # le candidat n'apporte rien de mesurable

    def test_rejects_noise(self):
        out = training_service.decide(synthetic(3000, seed=2, noise=True), AffinityWeights())
        self.assertFalse(out.promote)

    def test_validation_is_in_the_future_of_training(self):
        rows = synthetic(2000)
        train, valid = datasets.time_split(rows)
        self.assertLess(max(r.shown_at for r in train), min(r.shown_at for r in valid))

    def test_judges_on_random_slots_when_there_are_enough(self):
        out = training_service.decide(synthetic(6000, explore_every=2), AffinityWeights())
        self.assertEqual(out.validated_on, "explore")
        self.assertGreaterEqual(out.n_valid, training_service.UNBIASED_MIN)

    def test_falls_back_to_all_rows_and_says_so(self):
        out = training_service.decide(synthetic(1500, explore_every=1000), AffinityWeights())
        self.assertEqual(out.validated_on, "all")

    def test_too_little_data_raises(self):
        with self.assertRaises(ValueError):
            training_service.decide(synthetic(100), AffinityWeights())

    def test_one_sided_data_raises(self):
        rows = [datasets.TrainingRow(r.impression_id, 1, 2, r.shown_at, r.policy, r.propensity, 0, r.features, True) for r in synthetic(600)]
        with self.assertRaises(ValueError):
            training_service.decide(rows, AffinityWeights())


class HashedVectorTests(unittest.TestCase):
    def test_is_stable_and_unit_length(self):
        a = vectors.hashed_vector(["foot-barca", "plat-pate"], 64)
        b = vectors.hashed_vector(["plat-pate", "foot-barca"], 64)
        np.testing.assert_allclose(a, b)
        self.assertAlmostEqual(float(np.linalg.norm(a)), 1.0, places=5)

    def test_shared_interests_are_closer(self):
        base = vectors.hashed_vector(["a", "b", "c", "d"], 256)
        close = vectors.hashed_vector(["a", "b", "c", "x"], 256)
        far = vectors.hashed_vector(["p", "q", "r", "s"], 256)
        self.assertGreater(vectors.cosine(base, close), vectors.cosine(base, far))

    def test_empty_tokens_give_a_zero_vector_and_a_bad_dim_is_refused(self):
        self.assertEqual(float(np.linalg.norm(vectors.hashed_vector([], 32))), 0.0)
        with self.assertRaises(ValueError):
            vectors.hashed_vector(["a"], 0)


if __name__ == "__main__":
    unittest.main()


class PromotionGateTests(unittest.TestCase):
    ev = staticmethod(lambda auc, ll, n=500: training.Evaluation(auc, ll, n, 0.4))

    def test_first_learned_model_must_still_be_measurable_and_better_than_chance(self):
        self.assertEqual(training.should_promote(None, self.ev(0.7, 0.6))[0], True)
        self.assertIn("trop petite", training.should_promote(None, self.ev(0.7, 0.6, n=50))[1])
        self.assertIn("hasard", training.should_promote(None, self.ev(0.52, 0.69))[1])

    def test_needs_a_real_gain_over_the_champion(self):
        self.assertTrue(training.should_promote(self.ev(0.70, 0.60), self.ev(0.71, 0.60))[0])
        self.assertFalse(training.should_promote(self.ev(0.70, 0.60), self.ev(0.702, 0.60))[0])

    def test_probabilities_must_not_get_clearly_worse(self):
        self.assertFalse(training.should_promote(self.ev(0.70, 0.60), self.ev(0.75, 0.62))[0])
        # une dérive de bruit sur la perte ne bloque pas un vrai gain de classement
        self.assertTrue(training.should_promote(self.ev(0.70, 0.600), self.ev(0.72, 0.601))[0])
