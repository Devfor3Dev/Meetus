import copy
import json
import logging
import random
import unittest
from email.parser import BytesParser
from email.policy import HTTP

from PIL import Image

from intelligence import moderation as m
from intelligence.pipeline import run
from intelligence.contracts import ImageSubject, Verdict
from intelligence.providers.client import RemoteCaller, RemoteRejected, RetryPolicy, TransportResponse, encode_multipart
from intelligence.providers.parsing import InvalidModelOutput
from intelligence.providers.sightengine import SightengineImageModerator, parse_response


def setUpModule():
    logging.disable(logging.CRITICAL)


def tearDownModule():
    logging.disable(logging.NOTSET)


# Exemples repris de la documentation Sightengine (nudity-2.1 et face-analysis), réunis dans une réponse.
DOC_SAMPLE = {
    "status": "success",
    "request": {"id": "req_x", "timestamp": 1714997478.55, "operations": 2},
    "nudity": {
        "sexual_activity": 0.01, "sexual_display": 0.01, "erotica": 0.01, "very_suggestive": 0.01,
        "suggestive": 0.01, "mildly_suggestive": 0.01,
        "suggestive_classes": {"bikini": 0.01, "cleavage": 0.01, "lingerie": 0.01},
        "none": 0.99, "context": {"sea_lake_pool": 0.01, "outdoor_other": 0.99, "indoor_other": 0.01},
    },
    "faces": [{
        "x1": 0.435, "y1": 0.2439, "x2": 0.5675, "y2": 0.4991,
        "features": {"left_eye": {"x": 0.5288, "y": 0.334}},
        "attributes": {
            "glasses": {"sunglasses": 0.01, "no_sunglasses": 0.99},
            "angle": {"back": 0, "side": 0.001, "straight": 0.999},
            "filter": {"false": 1, "true": 0},
            "obstruction": {"complete": 0, "extreme": 0, "heavy": 0, "light": 0.335, "medium": 0.006, "none": 0.659},
            "quality": {"high": 0.413, "low": 0.001, "medium": 0.001, "perfect": 0.585},
        },
    }],
    "artificial_faces": [],
    "media": {"id": "med_x", "uri": "photo.jpg"},
}


def sample(**changes):
    data = copy.deepcopy(DOC_SAMPLE)
    for dotted, value in changes.items():
        target = data
        *path, last = dotted.split("__")
        for key in path:
            target = target[int(key)] if isinstance(target, list) else target[key]
        target[int(last) if isinstance(target, list) else last] = value
    return data


class FakeTransport:
    def __init__(self, *responses):
        self.responses, self.requests = list(responses), []

    def post(self, url, headers, body, timeout):
        self.requests.append((url, dict(headers), body))
        return self.responses.pop(0)


def reply(payload, status=200):
    return TransportResponse(status, json.dumps(payload).encode())


def moderator(*responses):
    transport = FakeTransport(*responses)
    caller = RemoteCaller(transport, RetryPolicy(max_attempts=3), sleep=lambda s: None, rng=random.Random(0))
    return SightengineImageModerator(caller, "user123", "secret456"), transport


PHOTO = Image.new("RGB", (120, 120), (90, 120, 150))


class ParseTests(unittest.TestCase):
    def test_documented_sample(self):
        out = parse_response(DOC_SAMPLE)
        self.assertEqual(out[m.EXPLICIT], 0.01)
        self.assertEqual(out[m.FACE_COUNT], 1.0)
        self.assertEqual(out[m.NOT_A_PHOTO], 0.0)
        self.assertEqual(out[m.FACE_OBSTRUCTION], 0.0)   # « light » et « medium » ne comptent pas
        self.assertEqual(out[m.FACE_LOW_QUALITY], 0.001)

    def test_explicit_is_the_max_of_explicit_classes_only(self):
        self.assertEqual(parse_response(sample(nudity__erotica=0.8))[m.EXPLICIT], 0.8)
        self.assertEqual(parse_response(sample(nudity__sexual_activity=0.7))[m.EXPLICIT], 0.7)
        # un maillot ou de la lingerie reste « suggestif », pas explicite
        self.assertEqual(parse_response(sample(nudity__very_suggestive=0.99, nudity__suggestive=0.99))[m.EXPLICIT], 0.01)

    def test_heavy_obstruction_sums_heavy_extreme_complete(self):
        data = sample(faces__0__attributes=dict(
            DOC_SAMPLE["faces"][0]["attributes"],
            obstruction={"complete": 0.2, "extreme": 0.3, "heavy": 0.1, "light": 0, "medium": 0, "none": 0.4}))
        self.assertAlmostEqual(parse_response(data)[m.FACE_OBSTRUCTION], 0.6)

    def test_no_real_face_and_artificial_face_means_not_a_photo(self):
        out = parse_response(sample(faces=[], artificial_faces=[{"x1": 0.1}]))
        self.assertEqual((out[m.FACE_COUNT], out[m.NOT_A_PHOTO]), (0.0, 1.0))

    def test_real_face_next_to_an_artificial_one_is_still_a_photo(self):
        out = parse_response(sample(artificial_faces=[{"x1": 0.1}]))   # une statue à l'arrière-plan
        self.assertEqual((out[m.FACE_COUNT], out[m.NOT_A_PHOTO]), (1.0, 0.0))

    def test_no_face_at_all_is_simply_no_face(self):
        out = parse_response(sample(faces=[], artificial_faces=[]))
        self.assertEqual((out[m.FACE_COUNT], out[m.NOT_A_PHOTO]), (0.0, 0.0))

    def test_every_schema_deviation_is_refused(self):
        broken = [
            sample(status="failure"),
            {k: v for k, v in DOC_SAMPLE.items() if k != "nudity"},
            sample(nudity__erotica=1.5),
            sample(nudity__erotica="0.1"),
            sample(nudity__erotica=True),
            sample(nudity__sexual_display=None),
            sample(faces="aucun"),
            sample(artificial_faces=None),
            sample(faces=["pas un objet"]),
            sample(faces__0__attributes={"quality": {"low": 0.1}}),
            sample(faces__0__attributes__quality={"high": 0.5}),
        ]
        for i, data in enumerate(broken):
            with self.assertRaises(InvalidModelOutput, msg=f"cas {i}"):
                parse_response(data)


class MultipartTests(unittest.TestCase):
    def test_roundtrip_with_binary_and_boundary_lookalike_data(self):
        nasty = b"\r\n--abc\r\n\x00\xff" * 3
        body, content_type = encode_multipart({"api_user": "u", "models": "nudity-2.1,face-analysis"}, {"media": ("photo.jpg", nasty, "image/jpeg")})
        msg = BytesParser(policy=HTTP).parsebytes(f"Content-Type: {content_type}\r\n\r\n".encode() + body)
        parts = {p.get_param("name", header="content-disposition"): p for p in msg.iter_parts()}
        self.assertEqual(parts["api_user"].get_content().strip(), "u")
        self.assertEqual(parts["models"].get_content().strip(), "nudity-2.1,face-analysis")
        self.assertEqual(parts["media"].get_payload(decode=True), nasty)
        self.assertEqual(parts["media"].get_filename(), "photo.jpg")

    def test_colliding_boundary_is_replaced(self):
        candidates = iter(["abcd", "efgh"])
        body, content_type = encode_multipart({"a": "contient abcd dedans"}, {}, new_boundary=lambda: next(candidates))
        self.assertTrue(content_type.endswith("boundary=efgh"))
        self.assertNotIn(b"--abcd", body)

    def test_header_injection_in_names_is_refused(self):
        for bad in ['a"b', "a\r\nX: y", "", "a\nb"]:
            with self.assertRaises(ValueError, msg=repr(bad)):
                encode_multipart({bad: "v"}, {})
            with self.assertRaises(ValueError, msg=repr(bad)):
                encode_multipart({}, {"media": (bad, b"x", "image/jpeg")})

    def test_boundary_is_never_found_in_payload(self):
        body, content_type = encode_multipart({"a": "x"}, {"f": ("f.bin", b"y" * 1000, "application/octet-stream")})
        boundary = content_type.split("boundary=")[1].encode()
        self.assertEqual(body.count(b"--" + boundary), 3)


class AnalyzerTests(unittest.TestCase):
    def test_request_shape_and_secret_stays_out_of_the_url(self):
        a, transport = moderator(reply(DOC_SAMPLE))
        a.analyze(ImageSubject(1, PHOTO))
        url, headers, body = transport.requests[0]
        self.assertEqual(url, "https://api.sightengine.com/1.0/check.json")
        self.assertNotIn("secret456", url)
        self.assertIn(b"secret456", body)
        self.assertIn(b'name="models"', body)
        self.assertIn(b"nudity-2.1,face-analysis", body)
        self.assertTrue(headers["content-type"].startswith("multipart/form-data; boundary="))

    def test_clean_photo_is_accepted(self):
        a, _ = moderator(reply(DOC_SAMPLE))
        r = run(ImageSubject(1, PHOTO), [a], require_face=True, required_signals=a.provides)
        self.assertEqual(r.decision.verdict, Verdict.ACCEPT, r.decision.reasons)

    def test_explicit_photo_is_rejected(self):
        a, _ = moderator(reply(sample(nudity__sexual_display=0.97)))
        self.assertEqual(run(ImageSubject(1, PHOTO), [a], require_face=True).decision.verdict, Verdict.REJECT)

    def test_two_faces_and_hidden_face_request_changes(self):
        two = sample(faces=DOC_SAMPLE["faces"] * 2)
        a, _ = moderator(reply(two))
        self.assertEqual(run(ImageSubject(1, PHOTO), [a], require_face=True).decision.reasons, ("several_faces",))
        hidden = sample(faces__0__attributes=dict(DOC_SAMPLE["faces"][0]["attributes"],
                        obstruction={"complete": 0.9, "extreme": 0, "heavy": 0, "light": 0, "medium": 0, "none": 0.1}))
        a, _ = moderator(reply(hidden))
        self.assertEqual(run(ImageSubject(1, PHOTO), [a], require_face=True).decision.reasons, ("face_obscured",))

    def test_low_quality_face_requests_a_change(self):
        low = sample(faces__0__attributes=dict(DOC_SAMPLE["faces"][0]["attributes"],
                     quality={"high": 0, "low": 0.9, "medium": 0.1, "perfect": 0}))
        a, _ = moderator(reply(low))
        self.assertEqual(run(ImageSubject(1, PHOTO), [a], require_face=True).decision.reasons, ("face_low_quality",))

    def test_throttling_is_retried_then_succeeds(self):
        throttled = reply({"status": "failure", "error": {"type": "usage_limit", "code": 33}}, 429)
        a, transport = moderator(throttled, reply(DOC_SAMPLE))
        self.assertEqual(a.analyze(ImageSubject(1, PHOTO))[m.FACE_COUNT], 1.0)
        self.assertEqual(len(transport.requests), 2)

    def test_bad_credentials_are_not_retried_and_message_has_no_secret(self):
        denied = reply({"status": "failure", "error": {"type": "credentials_error", "code": 1}}, 401)
        a, transport = moderator(denied)
        with self.assertRaises(RemoteRejected) as ctx:
            a.analyze(ImageSubject(1, PHOTO))
        self.assertEqual(len(transport.requests), 1)
        self.assertNotIn("secret456", str(ctx.exception))

    def test_outage_and_garbage_fail_closed(self):
        a, _ = moderator(*[reply({}, 503)] * 3)
        r = run(ImageSubject(1, PHOTO), [a], require_face=True)
        self.assertEqual(r.decision.verdict, Verdict.REVIEW)
        a, _ = moderator(reply({"status": "success"}))
        self.assertEqual(run(ImageSubject(1, PHOTO), [a], require_face=True).decision.verdict, Verdict.REVIEW)

    def test_tiny_image_fails_closed_without_calling_the_provider(self):
        a, transport = moderator()
        r = run(ImageSubject(1, Image.new("RGB", (5, 5))), [a], require_face=True)
        self.assertEqual(r.decision.verdict, Verdict.REVIEW)
        self.assertEqual(transport.requests, [])

    def test_credentials_are_required(self):
        with self.assertRaises(ValueError):
            SightengineImageModerator(moderator()[0]._caller, "", "x")


if __name__ == "__main__":
    unittest.main()
