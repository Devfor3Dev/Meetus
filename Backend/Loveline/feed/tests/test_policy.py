import unittest
from datetime import datetime, timedelta, timezone

import numpy as np

from feed import policy
from feed.policy import MediaRef

NOW = datetime(2026, 12, 2, 12, 0, tzinfo=timezone.utc)


class OppositeGenderTests(unittest.TestCase):
    def test_a_man_sees_women_and_a_woman_sees_men(self):
        self.assertEqual(policy.opposite_gender("M"), "F")
        self.assertEqual(policy.opposite_gender("F"), "M")

    def test_an_unknown_gender_matches_nobody(self):
        for gender in ("", "X", "m", None):
            self.assertIsNone(policy.opposite_gender(gender))

    def test_the_rule_makes_eligibility_strictly_heterosexual_and_mutual(self):
        from intelligence.eligibility import Preferences, Profile, mutually_eligible

        def person(uid, gender):
            wanted = policy.opposite_gender(gender)
            return Profile(uid, gender, 22, Preferences(frozenset({wanted} if wanted else ()), 18, 99))

        man, woman, other_man, other_woman, nobody = person(1, "M"), person(2, "F"), person(3, "M"), person(4, "F"), person(5, "")
        self.assertTrue(mutually_eligible(man, woman))
        self.assertTrue(mutually_eligible(woman, man))
        self.assertFalse(mutually_eligible(man, other_man))
        self.assertFalse(mutually_eligible(woman, other_woman))
        for p in (man, woman):
            self.assertFalse(mutually_eligible(p, nobody))
            self.assertFalse(mutually_eligible(nobody, p))


class ExploreTests(unittest.TestCase):
    def test_flags_follow_the_rate(self):
        rng = np.random.default_rng(0)
        flags = policy.explore_flags(20000, 0.05, rng)
        self.assertAlmostEqual(sum(flags) / len(flags), 0.05, delta=0.01)

    def test_rate_zero_and_one(self):
        rng = np.random.default_rng(0)
        self.assertFalse(any(policy.explore_flags(50, 0.0, rng)))
        self.assertTrue(all(policy.explore_flags(50, 1.0, rng)))

    def test_invalid_arguments(self):
        rng = np.random.default_rng(0)
        for size, rate in ((0, 0.1), (5, -0.1), (5, 1.1)):
            with self.assertRaises(ValueError):
                policy.explore_flags(size, rate, rng)

    def test_propensity_is_uniform_and_exact(self):
        self.assertAlmostEqual(policy.explore_propensity(0.05, 100), 0.0005)
        with self.assertRaises(ValueError):
            policy.explore_propensity(0.05, 0)

    def test_pick_explore_is_uniform(self):
        rng = np.random.default_rng(1)
        counts = {i: 0 for i in range(10)}
        for _ in range(6000):
            counts[policy.pick_explore(list(range(10)), set(), 1, rng)[0]] += 1
        self.assertTrue(all(abs(c - 600) < 120 for c in counts.values()), counts)

    def test_pick_explore_respects_exclusions_and_size(self):
        rng = np.random.default_rng(2)
        picked = policy.pick_explore([1, 2, 3, 4], {1, 2}, 5, rng)
        self.assertEqual(sorted(picked), [3, 4])
        self.assertEqual(policy.pick_explore([1], {1}, 3, rng), [])
        self.assertEqual(policy.pick_explore([1, 2], set(), 0, rng), [])


class ComposeTests(unittest.TestCase):
    def test_places_are_filled_in_order(self):
        out = policy.compose([1, 2, 3], [9, 8], [False, True, False])
        self.assertEqual(out, [(1, "ranked"), (9, "explore"), (2, "ranked")])

    def test_no_duplicates_even_if_lists_overlap(self):
        out = policy.compose([1, 2, 3], [2, 3], [True, False, False, False])
        self.assertEqual([u for u, _ in out], [2, 1, 3])

    def test_the_other_list_takes_over_when_one_runs_out(self):
        out = policy.compose([1], [7, 8, 9], [False, False, False])
        self.assertEqual(out, [(1, "ranked"), (7, "explore"), (8, "explore")])
        out = policy.compose([1, 2, 3], [], [True, True])
        self.assertEqual(out, [(1, "ranked"), (2, "ranked")])

    def test_short_when_nothing_is_left(self):
        self.assertEqual(policy.compose([], [], [False, True]), [])


class ResurfaceTests(unittest.TestCase):
    def test_gap_doubles(self):
        self.assertEqual(policy.resurface_gap(1, 30), timedelta(days=30))
        self.assertEqual(policy.resurface_gap(2, 30), timedelta(days=60))
        self.assertEqual(policy.resurface_gap(3, 30), timedelta(days=120))
        with self.assertRaises(ValueError):
            policy.resurface_gap(0, 30)

    def due(self, appearances, days_ago, **kw):
        return policy.resurface_due(appearances=appearances, last_decided_at=NOW - timedelta(days=days_ago),
                                    now=NOW, base_days=30, max_appearances=4, **kw)

    def test_second_chance_only_after_the_gap(self):
        self.assertFalse(self.due(1, 29))
        self.assertTrue(self.due(1, 30))

    def test_gaps_grow_with_each_appearance(self):
        self.assertFalse(self.due(2, 59))
        self.assertTrue(self.due(2, 60))
        self.assertFalse(self.due(3, 119))
        self.assertTrue(self.due(3, 120))

    def test_never_beyond_the_maximum(self):
        self.assertFalse(self.due(4, 10_000))


class MediaOrderTests(unittest.TestCase):
    V1, V2, P1, P2 = MediaRef(1, "video", 0), MediaRef(2, "video", 1), MediaRef(3, "photo", 0), MediaRef(4, "photo", 1)

    def ids(self, appearances, media):
        return [m.id for m in policy.ordered_media(appearances, media)]

    def test_first_appearance_opens_with_the_first_video(self):
        self.assertEqual(self.ids(0, [self.P1, self.V2, self.V1, self.P2]), [1, 2, 3, 4])

    def test_next_appearances_rotate_through_videos(self):
        media = [self.V1, self.V2, self.P1]
        self.assertEqual(self.ids(1, media)[0], 2)

    def test_single_video_hands_over_to_photos(self):
        media = [self.V1, self.P1, self.P2]
        self.assertEqual([self.ids(k, media)[0] for k in range(4)], [1, 3, 4, 1])

    def test_everything_stays_in_the_list(self):
        for k in range(6):
            self.assertEqual(sorted(self.ids(k, [self.V1, self.V2, self.P1, self.P2])), [1, 2, 3, 4])

    def test_photos_only_and_empty(self):
        self.assertEqual(self.ids(1, [self.P1, self.P2]), [4, 3])
        self.assertEqual(self.ids(0, []), [])


if __name__ == "__main__":
    unittest.main()
