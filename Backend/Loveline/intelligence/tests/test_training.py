import unittest

import numpy as np

from intelligence.ranking import AffinityWeights
from intelligence.training import MIN_ROWS, SwipeRow, auc, fit_affinity, split_by_time


def synthetic(n, seed, planted=AffinityWeights(bias=-1.5, cosine=3.0, interests=2.0, filiere=0.8)):
    rng = np.random.default_rng(seed)
    rows = []
    for _ in range(n):
        c, j, f = rng.uniform(-1, 1), rng.uniform(0, 1), bool(rng.integers(0, 2))
        z = planted.bias + planted.cosine * c + planted.interests * j + planted.filiere * f
        rows.append(SwipeRow(c, j, f, bool(rng.random() < 1 / (1 + np.exp(-z)))))
    return rows


class AffinityTrainingTests(unittest.TestCase):
    def test_recovers_planted_weights_and_generalizes(self):
        train, valid = split_by_time(synthetic(6000, 1), 0.2)
        w = fit_affinity(train)
        self.assertAlmostEqual(w.cosine, 3.0, delta=0.5)
        self.assertAlmostEqual(w.interests, 2.0, delta=0.5)
        self.assertGreater(auc(valid, w), 0.75)

    def test_learned_beats_arbitrary_default_weights(self):
        train, valid = split_by_time(synthetic(6000, 2, AffinityWeights(-1.5, 0.2, 4.0, 0.0)), 0.2)
        self.assertGreater(auc(valid, fit_affinity(train)), auc(valid, AffinityWeights()))

    def test_refuses_too_little_or_degenerate_data(self):
        with self.assertRaises(ValueError):
            fit_affinity(synthetic(MIN_ROWS - 1, 3))
        with self.assertRaises(ValueError):
            fit_affinity([SwipeRow(0.1, 0.1, False, True)] * MIN_ROWS)
        with self.assertRaises(ValueError):
            fit_affinity(synthetic(500, 4), regularization=0)

    def test_split_is_chronological(self):
        rows = [SwipeRow(float(i), 0, False, i % 2 == 0) for i in range(10)]
        train, valid = split_by_time(rows, 0.2)
        self.assertEqual([r.cosine for r in valid], [8.0, 9.0])
        with self.assertRaises(ValueError):
            split_by_time(rows, 1.0)


if __name__ == "__main__":
    unittest.main()
