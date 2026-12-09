import io
import unittest

import numpy as np
from PIL import Image, ImageFilter

from intelligence import quality
from intelligence.phash import HashIndex, dhash, dhash_with_mirror, hamming
from intelligence.video import pick_keyframes


def structured_image(seed: int, size: int = 256) -> Image.Image:
    rng = np.random.default_rng(seed)
    low = rng.integers(0, 256, size=(8, 8), dtype=np.uint8)
    return Image.fromarray(low).resize((size, size), Image.Resampling.BICUBIC).convert("RGB")


class DHashTests(unittest.TestCase):
    def test_same_photo_survives_resize_and_jpeg(self):
        original = structured_image(1)
        small = original.resize((96, 96))
        buf = io.BytesIO()
        original.save(buf, "JPEG", quality=60)
        recompressed = Image.open(io.BytesIO(buf.getvalue()))
        self.assertLessEqual(hamming(dhash(original), dhash(small)), 6)
        self.assertLessEqual(hamming(dhash(original), dhash(recompressed)), 6)

    def test_different_photos_are_far_apart(self):
        distances = [hamming(dhash(structured_image(a)), dhash(structured_image(b))) for a, b in [(1, 2), (3, 4), (5, 6)]]
        self.assertTrue(all(d > 12 for d in distances), distances)

    def test_mirror_variant_matches_flipped_upload(self):
        original = structured_image(7)
        flipped = original.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        self.assertEqual(dhash(flipped), dhash_with_mirror(original)[1])


class HashIndexTests(unittest.TestCase):
    def test_empty_index(self):
        self.assertEqual(HashIndex().nearest_other_owner(123, owner_id=1), (64, None))

    def test_ignores_own_photos(self):
        idx = HashIndex()
        idx.add_many(1, [0b1010])
        self.assertEqual(idx.nearest_other_owner(0b1010, owner_id=1), (64, None))

    def test_finds_nearest_foreign_owner(self):
        idx = HashIndex()
        idx.add_many(1, [0])
        idx.add_many(2, [0b111])
        idx.add_many(3, [(1 << 64) - 1])
        distance, owner = idx.nearest_other_owner(0b1, owner_id=1)
        self.assertEqual((distance, owner), (2, 2))

    def test_handles_top_bit(self):
        idx = HashIndex()
        idx.add_many(2, [1 << 63])
        self.assertEqual(idx.nearest_other_owner(1 << 63, owner_id=1), (0, 2))

    def test_add_empty_is_noop(self):
        idx = HashIndex()
        idx.add_many(1, [])
        self.assertEqual(len(idx), 0)


class QualityTests(unittest.TestCase):
    def test_blur_lowers_sharpness(self):
        rng = np.random.default_rng(0)
        noisy = Image.fromarray(rng.integers(0, 256, size=(200, 200), dtype=np.uint8))
        blurred = noisy.filter(ImageFilter.GaussianBlur(6))
        self.assertGreater(quality.sharpness(quality.to_gray(noisy)), 10 * quality.sharpness(quality.to_gray(blurred)))

    def test_flat_image_has_zero_sharpness_and_known_brightness(self):
        flat = Image.new("RGB", (64, 64), (100, 100, 100))
        gray = quality.to_gray(flat)
        self.assertEqual(quality.sharpness(gray), 0.0)
        self.assertAlmostEqual(quality.brightness(gray), 100.0, delta=1.0)

    def test_tiny_image_is_rejected(self):
        with self.assertRaises(ValueError):
            quality.to_gray(Image.new("RGB", (2, 50)))


class KeyframeTests(unittest.TestCase):
    def test_keeps_only_distinct_frames(self):
        a, b = 0, (1 << 20) - 1
        self.assertEqual(pick_keyframes([a, a, a ^ 1, b, b, a], max_frames=8, min_distance=10), [0, 3])

    def test_respects_max_frames(self):
        hashes = [(1 << (4 * i)) - 1 for i in range(10)]
        self.assertEqual(len(pick_keyframes(hashes, max_frames=3, min_distance=2)), 3)

    def test_empty_and_invalid(self):
        self.assertEqual(pick_keyframes([]), [])
        with self.assertRaises(ValueError):
            pick_keyframes([1], max_frames=0)


if __name__ == "__main__":
    unittest.main()
