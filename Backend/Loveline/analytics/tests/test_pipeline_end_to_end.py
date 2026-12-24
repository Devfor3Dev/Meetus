"""Le trajet complet sans Django : classer, journaliser, swiper, construire le jeu, entraîner, décider.

Un campus synthétique où l'on connaît la vérité (la probabilité de like dépend de la proximité et des intérêts).
On vérifie que ce qui est journalisé au moment de l'affichage suffit à retrouver cette vérité, et que le modèle
appris est préféré à un réglage à la main volontairement mauvais."""
import unittest
from datetime import datetime, timedelta, timezone

import numpy as np

from analytics import datasets, quality
from feed import policy
from intelligence import training_service
from intelligence.ranking import AffinityWeights, Person, rank, score_candidate

T0 = datetime(2026, 11, 1, tzinfo=timezone.utc)
TRUE = AffinityWeights(bias=-1.2, cosine=3.0, interests=2.0, filiere=0.6)


def unit(x):
    return x / np.linalg.norm(x)


def simulate(n_users=300, rounds=5, size=10, explore_rate=0.1, seed=0):
    rng = np.random.default_rng(seed)
    dim, kinds = 16, 6
    centers = rng.normal(size=(kinds, dim))
    kind = rng.integers(0, kinds, size=n_users)
    vec = (centers[kind] + 0.7 * rng.normal(size=(n_users, dim))).astype("float32")
    tags = [frozenset(f"t{(kind[i] * 4 + j) % 24}" for j in rng.choice(4, size=2, replace=False)) for i in range(n_users)]
    fil = rng.integers(0, 6, size=n_users)
    gender = np.array([0] * (n_users // 2) + [1] * (n_users - n_users // 2))
    views = np.zeros(n_users, int)
    likes = np.zeros(n_users, int)
    seen = [set() for _ in range(n_users)]
    rows, clock, rid = [], 0, 0

    def person(i):
        return Person(i, vec[i], vec[i], tags[i], int(fil[i]), int(likes[i]), int(views[i]))

    def truth(i, j):
        cos = float(unit(vec[i]) @ unit(vec[j]))
        inter = len(tags[i] & tags[j]) / len(tags[i] | tags[j])
        z = TRUE.bias + TRUE.cosine * cos + TRUE.interests * inter + TRUE.filiere * float(fil[i] == fil[j])
        return 1 / (1 + np.exp(-z))

    for _ in range(rounds):
        for i in range(n_users):
            pool = [person(j) for j in range(n_users) if gender[j] != gender[i] and j not in seen[i]]
            if not pool:
                continue
            me = person(i)
            flags = policy.explore_flags(size, explore_rate, rng)
            ranked = rank(me, pool, size, rng, AffinityWeights())
            ids = [s.user_id for s in ranked]
            explore = policy.pick_explore([p.user_id for p in pool], set(ids), sum(flags), rng)
            scored = {s.user_id: s for s in ranked}
            for uid, label in policy.compose(ids, explore, flags):
                if uid not in scored:
                    scored[uid] = score_candidate(me, person(uid), AffinityWeights(), rng)
                liked = bool(rng.random() < truth(i, uid))
                clock += 1
                rid += 1
                rows.append(datasets.TrainingRow(
                    rid, i, uid, T0 + timedelta(seconds=clock), label,
                    policy.explore_propensity(explore_rate, len(pool)) if label == policy.EXPLORE else None, 0,
                    scored[uid].features.as_dict(), liked))
                seen[i].add(uid)
                views[uid] += 1
                likes[uid] += liked
    return rows


class EndToEndTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rows = simulate()

    def test_what_is_logged_passes_the_quality_checks(self):
        check_rows = [quality.ImpressionCheckRow(r.impression_id, r.position, r.policy, r.propensity, r.features, r.shown_at, "like" if r.liked else "dislike", r.shown_at + timedelta(seconds=3)) for r in self.rows]
        self.assertEqual(quality.check_impressions(check_rows), [])
        self.assertEqual(quality.check_label_balance(sum(r.liked for r in self.rows), len(self.rows)), [])

    def test_there_is_an_unbiased_slice_with_exact_propensities(self):
        explore = datasets.unbiased(self.rows)
        self.assertGreater(len(explore), 150)
        self.assertTrue(all(0 < r.propensity < 1 for r in explore))

    def test_the_learned_model_beats_a_wrong_hand_tuned_one_on_the_random_slice(self):
        wrong = AffinityWeights(bias=0.0, cosine=-0.3, interests=0.0, filiere=0.0)
        out = training_service.decide(datasets.clean(self.rows)[0], wrong)
        self.assertTrue(out.promote, out.reason)
        self.assertEqual(out.validated_on, "explore" if out.n_valid >= training_service.UNBIASED_MIN else "all")
        self.assertGreater(out.challenger.auc, 0.6)
        self.assertGreater(out.weights.cosine, 0)

    def test_the_manifest_identifies_the_dataset(self):
        rows, dropped = datasets.clean(self.rows)
        m = datasets.manifest(datasets.to_frame(rows), dropped=dropped)
        self.assertEqual((m["rows"], m["dropped_unusable"]), (len(self.rows), 0))
        self.assertEqual(len(m["sha256"]), 64)


if __name__ == "__main__":
    unittest.main()
