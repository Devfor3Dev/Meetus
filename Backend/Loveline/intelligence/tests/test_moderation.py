import math
import unittest

from intelligence import moderation as m
from intelligence.pipeline import run
from intelligence.contracts import Verdict


class DecideTests(unittest.TestCase):
    def test_clean_content_is_accepted(self):
        d = m.decide({m.EXPLICIT: 0.01, m.SHARPNESS: 300.0, m.BRIGHTNESS: 120.0, m.FACE_COUNT: 1})
        self.assertEqual(d.verdict, Verdict.ACCEPT)
        self.assertEqual(d.reasons, ())

    def test_explicit_thresholds(self):
        self.assertEqual(m.decide({m.EXPLICIT: 0.95}).verdict, Verdict.REJECT)
        self.assertEqual(m.decide({m.EXPLICIT: 0.60}).verdict, Verdict.REVIEW)
        self.assertEqual(m.decide({m.EXPLICIT: 0.49}).verdict, Verdict.ACCEPT)

    def test_boundary_is_inclusive(self):
        self.assertEqual(m.decide({m.EXPLICIT: 0.90}).verdict, Verdict.REJECT)

    def test_missing_expected_signal_goes_to_review(self):
        d = m.decide({}, expected={m.EXPLICIT})
        self.assertEqual(d.verdict, Verdict.REVIEW)
        self.assertIn("analyzer_missing:explicit_content", d.reasons)

    def test_nan_is_never_accepted(self):
        d = m.decide({m.EXPLICIT: math.nan}, expected={m.EXPLICIT})
        self.assertEqual(d.verdict, Verdict.REVIEW)
        self.assertIn("invalid_signal:explicit_content", d.reasons)

    def test_nan_unexpected_is_ignored_not_crashing(self):
        self.assertEqual(m.decide({m.SHARPNESS: math.nan}).verdict, Verdict.ACCEPT)

    def test_face_rules_only_when_required(self):
        self.assertEqual(m.decide({m.FACE_COUNT: 0}).verdict, Verdict.ACCEPT)
        d = m.decide({m.FACE_COUNT: 0}, require_face=True)
        self.assertEqual((d.verdict, d.reasons), (Verdict.REQUEST_CHANGE, ("no_face",)))
        d = m.decide({m.FACE_COUNT: 3}, require_face=True)
        self.assertEqual(d.reasons, ("several_faces",))

    def test_duplicate_photo_goes_to_review(self):
        self.assertEqual(m.decide({m.DUPLICATE_DISTANCE: 3}).verdict, Verdict.REVIEW)
        self.assertEqual(m.decide({m.DUPLICATE_DISTANCE: 64}).verdict, Verdict.ACCEPT)
        self.assertEqual(m.decide({m.DUPLICATE_DISTANCE: 6}).verdict, Verdict.REVIEW)
        self.assertEqual(m.decide({m.DUPLICATE_DISTANCE: 7}).verdict, Verdict.ACCEPT)

    def test_selfie_mismatch_never_rejects_automatically(self):
        d = m.decide({m.FACE_MATCH: 0.05})
        self.assertEqual(d.verdict, Verdict.REVIEW)

    def test_worst_verdict_wins_and_reasons_are_ordered_by_severity(self):
        d = m.decide({m.EXPLICIT: 0.97, m.SHARPNESS: 1.0, m.BRIGHTNESS: 10.0})
        self.assertEqual(d.verdict, Verdict.REJECT)
        self.assertEqual(d.reasons[0], "explicit_content")
        self.assertEqual(set(d.reasons), {"explicit_content", "blurry", "too_dark"})

    def test_text_flags(self):
        self.assertEqual(m.decide({m.CONTACT_INFO: 1.0}).verdict, Verdict.REQUEST_CHANGE)
        self.assertEqual(m.decide({m.SCAM_HINT: 1.0}).verdict, Verdict.REVIEW)
        self.assertEqual(m.decide({m.TOXICITY: 0.7}).verdict, Verdict.REVIEW)

    def test_invalid_policy_is_rejected(self):
        with self.assertRaises(ValueError):
            m.Policy(explicit_review=0.9, explicit_reject=0.5)
        with self.assertRaises(ValueError):
            m.Policy(min_brightness=200, max_brightness=100)


class FakeOk:
    name = "ok"
    provides = frozenset({m.EXPLICIT})

    def analyze(self, subject):
        return {m.EXPLICIT: 0.02}


class FakeBroken:
    name = "broken"
    provides = frozenset({m.SHARPNESS})

    def analyze(self, subject):
        raise RuntimeError("modèle indisponible")


class PipelineTests(unittest.TestCase):
    def test_required_signal_without_any_analyzer_goes_to_review(self):
        r = run(object(), [FakeOk()], required_signals={m.FACE_COUNT})
        self.assertEqual(r.decision.verdict, Verdict.REVIEW)
        self.assertIn("analyzer_missing:face_count", r.decision.reasons)

    def test_all_analyzers_ok(self):
        r = run(object(), [FakeOk()])
        self.assertEqual(r.decision.verdict, Verdict.ACCEPT)
        self.assertEqual(r.failed, ())

    def test_one_broken_analyzer_fails_closed_but_others_still_run(self):
        with self.assertLogs("intelligence.pipeline", level="ERROR"):
            r = run(object(), [FakeBroken(), FakeOk()])
        self.assertEqual(r.decision.verdict, Verdict.REVIEW)
        self.assertEqual(r.failed, ("broken",))
        self.assertIn(m.EXPLICIT, r.signals)
        self.assertIn("analyzer_missing:sharpness", r.decision.reasons)


if __name__ == "__main__":
    unittest.main()
