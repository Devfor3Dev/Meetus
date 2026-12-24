import unittest
import uuid
from datetime import datetime, timedelta, timezone

from analytics import events

NOW = datetime(2026, 12, 2, 12, 0, tzinfo=timezone.utc)


def ev(**kw):
    base = {"event_id": str(uuid.uuid4()), "type": "video_play", "occurred_at": NOW.isoformat(), "payload": {"media_id": 7, "position_ms": 1200}}
    base.update(kw)
    return base


def check(*raw):
    return events.validate_batch(list(raw), NOW)


class ValidateBatchTests(unittest.TestCase):
    def test_a_valid_event_is_accepted_with_a_clean_payload(self):
        accepted, rejected = check(ev(payload={"media_id": 7, "position_ms": 1200, "secret": "x"}))
        self.assertEqual(rejected, [])
        self.assertEqual(accepted[0].payload, {"media_id": 7, "position_ms": 1200})  # champ inconnu jeté

    def test_one_bad_event_does_not_sink_the_batch(self):
        accepted, rejected = check(ev(), ev(type="nimporte"), ev())
        self.assertEqual(len(accepted), 2)
        self.assertEqual([(r.index, r.code) for r in rejected], [(1, "unknown_type")])

    def test_server_only_types_are_refused(self):
        for kind in ("swipe", "feed_request"):
            self.assertEqual(check(ev(type=kind))[1][0].code, "server_only")

    def test_bad_ids_and_timestamps(self):
        self.assertEqual(check(ev(event_id="pas-un-uuid"))[1][0].code, "bad_event_id")
        self.assertEqual(check(ev(event_id=None))[1][0].code, "bad_event_id")
        self.assertEqual(check(ev(occurred_at="hier"))[1][0].code, "bad_timestamp")
        self.assertEqual(check(ev(occurred_at="2026-12-02T12:00:00"))[1][0].code, "bad_timestamp")  # sans fuseau
        self.assertEqual(check(ev(occurred_at=12345))[1][0].code, "bad_timestamp")

    def test_z_suffix_and_offsets_are_normalised_to_utc(self):
        accepted, _ = check(ev(occurred_at="2026-12-02T13:00:00+01:00"), ev(occurred_at="2026-12-02T12:00:00Z"))
        self.assertTrue(all(a.occurred_at == NOW for a in accepted))

    def test_too_old_is_refused(self):
        old = (NOW - events.MAX_AGE - timedelta(seconds=1)).isoformat()
        self.assertEqual(check(ev(occurred_at=old))[1][0].code, "too_old")
        ok = (NOW - events.MAX_AGE + timedelta(seconds=1)).isoformat()
        self.assertEqual(len(check(ev(occurred_at=ok))[0]), 1)

    def test_a_phone_clock_in_the_future_is_clamped_to_server_time(self):
        future = (NOW + timedelta(hours=3)).isoformat()
        accepted, rejected = check(ev(occurred_at=future))
        self.assertEqual(rejected, [])
        self.assertEqual(accepted[0].occurred_at, NOW)

    def test_payload_rules(self):
        for payload in ({"media_id": 7, "position_ms": -1}, {"media_id": "7"}, {"position_ms": 5}, {"media_id": True}, "x", {"media_id": 7, "position_ms": 10**9}):
            self.assertEqual(check(ev(payload=payload))[1][0].code, "bad_payload", payload)
        self.assertEqual(len(check(ev(type="session_start", payload=None))[0]), 1)

    def test_oversized_payload_is_refused(self):
        self.assertEqual(check(ev(payload={"media_id": 1, "blob": "x" * 5000}))[1][0].code, "bad_payload")

    def test_duplicates_inside_a_batch(self):
        same = ev()
        accepted, rejected = check(same, same)
        self.assertEqual((len(accepted), rejected[0].code), (1, "duplicate_in_batch"))

    def test_optional_request_and_subject_ids(self):
        rid = str(uuid.uuid4())
        accepted, _ = check(ev(request_id=rid, subject_id=42))
        self.assertEqual((str(accepted[0].request_id), accepted[0].subject_id), (rid, 42))
        self.assertEqual(check(ev(request_id="x"))[1][0].code, "bad_request_id")
        self.assertEqual(check(ev(subject_id=0))[1][0].code, "bad_subject")
        self.assertEqual(check(ev(subject_id="3"))[1][0].code, "bad_subject")

    def test_batch_limits(self):
        with self.assertRaises(events.BatchTooLarge):
            events.validate_batch([ev() for _ in range(events.MAX_BATCH + 1)], NOW)
        with self.assertRaises(ValueError):
            events.validate_batch({"a": 1}, NOW)
        self.assertEqual(len(events.validate_batch([ev() for _ in range(events.MAX_BATCH)], NOW)[0]), events.MAX_BATCH)

    def test_non_objects_in_the_list(self):
        self.assertEqual(check("x", 5, None)[1][0].code, "not_an_object")


if __name__ == "__main__":
    unittest.main()
