import io
import unittest

import numpy as np
from PIL import Image

from intelligence import moderation as m
from intelligence.analyzers import DuplicateAnalyzer, QualityAnalyzer
from intelligence.eligibility import Preferences, Profile
from intelligence.feed_assembly import Entry, build_feed
from intelligence.media_io import InvalidImage, MAX_BYTES, load_image_safely, prepare_for_remote
from intelligence.phash import HashIndex, dhash
from intelligence.pipeline import run
from intelligence.ranking import Person
from intelligence.contracts import ImageSubject, Verdict
from intelligence.vectors import unit


def png_bytes(img: Image.Image, fmt="PNG") -> bytes:
    buf = io.BytesIO()
    img.save(buf, fmt)
    return buf.getvalue()


def textured(seed=0, size=200):
    rng = np.random.default_rng(seed)
    low = rng.integers(0, 256, size=(40, 40), dtype=np.uint8)
    return Image.fromarray(low).resize((size, size), Image.Resampling.NEAREST).convert("RGB")


class LoadImageTests(unittest.TestCase):
    def test_valid_jpeg(self):
        img = load_image_safely(png_bytes(textured(), "JPEG"))
        self.assertEqual(img.size, (200, 200))

    def test_rejections(self):
        for data in [b"", b"not an image at all", png_bytes(textured(), "GIF"), b"\x89PNG\r\n\x1a\n" + b"0" * 20]:
            with self.assertRaises(InvalidImage):
                load_image_safely(data)

    def test_too_heavy(self):
        with self.assertRaises(InvalidImage):
            load_image_safely(b"\xff\xd8" + b"0" * MAX_BYTES)

    def test_pixel_bomb_is_refused_before_decoding(self):
        bomb = Image.new("1", (9000, 9000))
        data = png_bytes(bomb)
        self.assertLess(len(data), MAX_BYTES)
        with self.assertRaises(InvalidImage):
            load_image_safely(data)

    def test_truncated_file(self):
        data = png_bytes(textured(), "PNG")
        with self.assertRaises(InvalidImage):
            load_image_safely(data[: len(data) // 2])


class PrepareForRemoteTests(unittest.TestCase):
    def test_exif_gps_is_stripped_and_size_is_bounded(self):
        img = textured(9, size=2400)
        exif = Image.Exif()
        exif[0x8825] = {1: "N"}   # bloc GPS
        exif[0x010F] = "AppareilTest"
        buf = io.BytesIO()
        img.save(buf, "JPEG", exif=exif)
        original = Image.open(io.BytesIO(buf.getvalue()))
        self.assertIn(0x010F, original.getexif())
        sent = Image.open(io.BytesIO(prepare_for_remote(original)))
        self.assertEqual(len(sent.getexif()), 0)
        self.assertLessEqual(max(sent.size), 1024)
        self.assertEqual(sent.format, "JPEG")

    def test_palette_and_alpha_images_are_converted(self):
        rgba = Image.new("RGBA", (50, 50), (255, 0, 0, 128))
        self.assertEqual(Image.open(io.BytesIO(prepare_for_remote(rgba))).mode, "RGB")


class PhotoPipelineTests(unittest.TestCase):
    def analyzers(self, index=None):
        return [QualityAnalyzer(), DuplicateAnalyzer(index or HashIndex())]

    def test_sharp_unique_photo_is_accepted(self):
        r = run(ImageSubject(1, textured(1)), self.analyzers())
        self.assertEqual(r.decision.verdict, Verdict.ACCEPT, r.decision.reasons)

    def test_flat_photo_requests_a_change(self):
        r = run(ImageSubject(1, Image.new("RGB", (120, 120), (120, 120, 120))), self.analyzers())
        self.assertEqual(r.decision.verdict, Verdict.REQUEST_CHANGE)
        self.assertIn("blurry", r.decision.reasons)

    def test_stolen_photo_goes_to_review(self):
        photo = textured(3)
        index = HashIndex()
        index.add_many(owner_id=99, hashes=[dhash(photo)])
        r = run(ImageSubject(1, photo), self.analyzers(index))
        self.assertEqual(r.decision.verdict, Verdict.REVIEW)
        self.assertIn("photo_used_by_other_account", r.decision.reasons)

    def test_mirrored_stolen_photo_is_also_caught(self):
        photo = textured(4)
        index = HashIndex()
        index.add_many(99, [dhash(photo)])
        flipped = photo.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        r = run(ImageSubject(1, flipped), self.analyzers(index))
        self.assertIn("photo_used_by_other_account", r.decision.reasons)

    def test_reuploading_own_photo_is_not_a_duplicate(self):
        photo = textured(5)
        index = HashIndex()
        index.add_many(1, [dhash(photo)])
        r = run(ImageSubject(1, photo), self.analyzers(index))
        self.assertEqual(r.decision.verdict, Verdict.ACCEPT)


def entry(uid, gender, age, wants, vec, taste=None, views=50, likes=15):
    vec = unit(np.array(vec, dtype=np.float32))
    person = Person(uid, vec, unit(np.array(taste, dtype=np.float32)) if taste else vec, frozenset(), None, likes, views)
    return Entry(Profile(uid, gender, age, Preferences(frozenset(wants), 18, 30)), person)


class FeedTests(unittest.TestCase):
    def test_filters_then_ranks(self):
        viewer = entry(1, "f", 21, {"m"}, [1, 0])
        pool = [
            entry(2, "m", 22, {"f"}, [1, 0.1]),
            entry(3, "m", 22, {"f"}, [0.9, 0.2]),
            entry(4, "m", 22, {"m"}, [1, 0]),    # ne veut pas de viewer
            entry(5, "f", 22, {"m"}, [1, 0]),    # viewer ne veut pas de f
            entry(6, "m", 22, {"f"}, [1, 0]),    # déjà vu
            entry(7, "m", 22, {"f"}, [1, 0]),    # bloqué
            entry(8, "m", 40, {"f"}, [1, 0]),    # hors fourchette d'âge
            viewer,                               # soi-même
        ]
        out = build_feed(viewer, pool, seen={6}, blocked={7}, k=10, rng=np.random.default_rng(0))
        self.assertEqual(sorted(s.user_id for s in out), [2, 3])

    def test_empty_when_nobody_qualifies(self):
        viewer = entry(1, "f", 21, {"m"}, [1, 0])
        self.assertEqual(build_feed(viewer, [], seen=(), blocked=(), k=5, rng=np.random.default_rng(0)), [])

    def test_never_exceeds_k(self):
        viewer = entry(1, "f", 21, {"m"}, [1, 0])
        pool = [entry(i, "m", 22, {"f"}, [1, i / 100]) for i in range(2, 40)]
        out = build_feed(viewer, pool, seen=(), blocked=(), k=5, rng=np.random.default_rng(0))
        self.assertEqual(len(out), 5)


if __name__ == "__main__":
    unittest.main()
