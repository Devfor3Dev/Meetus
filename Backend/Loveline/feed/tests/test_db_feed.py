"""Tests du fil avec la base (Django TestCase). Non exécutés dans l'environnement de rédaction : à lancer avec
`python manage.py test feed analytics`. Les règles pures sont déjà couvertes par test_policy.py."""
import json
import uuid
from datetime import timedelta

import numpy as np
from django.contrib.auth import get_user_model
from django.test import Client, TestCase, override_settings
from django.utils import timezone

from analytics.models import Event
from feed import policy, services
from feed.models import Block, Boost, Impression, Match, Preference, ProfileStats, SuperLike
from subscriptions.models import Subscription
from likes.models import Like
from users.models import Filiere, Interest, ProfileMedia

User = get_user_model()


def make_user(name, gender, age=22, ready=True, videos=1, photos=1, **extra):
    user = User.objects.create_user(username=name, email=f"{name}@exemple.tg", password="x" * 12, gender=gender, age=age, profile_complete=True, first_name=name, **extra)
    if ready:
        for i in range(videos):
            ProfileMedia.objects.create(user=user, kind="video", position=i, original=f"o{name}{i}.mp4", stream=f"s{name}{i}.mp4", thumbnail=f"t{name}{i}.jpg", duration_ms=9000, status="ready")
        for i in range(photos):
            ProfileMedia.objects.create(user=user, kind="photo", position=i, original=f"o{name}{i}.jpg", stream=f"p{name}{i}.jpg", status="ready")
    return user


@override_settings(FEED_EXPLORE_RATE=0.0, ASYNC_JOBS=False, VECTOR_DIM=32)
class BuildFeedTests(TestCase):
    def setUp(self):
        self.viewer = make_user("awa", "F")
        self.men = [make_user(f"m{i}", "M") for i in range(12)]
        self.rng = np.random.default_rng(1)

    def feed(self, size=5, **kw):
        return services.build_feed(self.viewer, size=size, rng=self.rng, **kw)

    def test_serves_only_eligible_profiles_and_journals_each_one(self):
        make_user("fille", "F")                      # genre non voulu
        make_user("sans_media", "M", ready=False)    # aucun média prêt
        page = self.feed()
        shown = {it.user.pk for it in page.items}
        self.assertEqual(len(page.items), 5)
        self.assertTrue(shown <= {m.pk for m in self.men})
        imps = Impression.objects.filter(request_id=page.request_id)
        self.assertEqual(imps.count(), 5)
        for imp in imps:
            self.assertEqual(imp.viewer, self.viewer)
            self.assertIn("cosine", imp.features)
            self.assertEqual(imp.features["v"], 1)
            self.assertEqual(imp.decision, "")
        self.assertEqual(Event.objects.filter(type="feed_request", request_id=page.request_id).count(), 1)
        self.assertEqual(ProfileStats.objects.filter(user_id__in=shown, views=1).count(), 5)

    def test_videos_come_first_in_each_profile(self):
        for it in self.feed().items:
            self.assertEqual(it.media[0].kind, "video")

    def test_a_second_call_does_not_repeat_profiles_still_in_flight(self):
        first = {it.user.pk for it in self.feed().items}
        second = {it.user.pk for it in self.feed().items}
        self.assertFalse(first & second)

    def test_blocked_users_never_appear_in_either_direction(self):
        Block.objects.create(blocker=self.viewer, blocked=self.men[0])
        Block.objects.create(blocker=self.men[1], blocked=self.viewer)
        shown = {it.user.pk for it in self.feed(size=10).items}
        self.assertNotIn(self.men[0].pk, shown)
        self.assertNotIn(self.men[1].pk, shown)

    def test_a_woman_only_sees_men_and_a_man_only_sees_women(self):
        make_user("amie", "F")
        self.assertEqual({it.user.gender for it in self.feed(size=15).items}, {"M"})
        paul = make_user("paul", "M")
        self.assertEqual({it.user.gender for it in services.build_feed(paul, size=15, rng=self.rng).items}, {"F"})

    def test_a_user_without_a_gender_sees_nobody_and_is_seen_by_nobody(self):
        nobody = make_user("sans_genre", "")
        self.assertEqual(services.build_feed(nobody, size=5, rng=self.rng).items, [])
        self.assertNotIn(nobody.pk, {it.user.pk for it in self.feed(size=15).items})

    def test_age_range_of_the_viewer_is_applied(self):
        old = make_user("vieux", "M", age=40)
        Preference.objects.update_or_create(user=self.viewer, defaults={"age_min": 18, "age_max": 30})
        self.assertNotIn(old.pk, {it.user.pk for it in self.feed(size=15).items})

    def test_decided_profiles_are_not_reproposed(self):
        page = self.feed()
        services.record_swipe(self.viewer, page.items[0].impression.pk, "pass")
        later = timezone.now() + timedelta(hours=1)
        again = {it.user.pk for it in self.feed(size=15, now=later).items}
        self.assertNotIn(page.items[0].user.pk, again)

    def test_a_passed_profile_returns_after_the_gap_with_another_media(self):
        target = self.men[0]
        ProfileMedia.objects.create(user=target, kind="photo", position=1, original="x.jpg", stream="x2.jpg", status="ready")
        for u in self.men[1:]:
            Block.objects.create(blocker=self.viewer, blocked=u)
        first = self.feed(size=1)
        imp = first.items[0].impression
        services.record_swipe(self.viewer, imp.pk, "pass", now=timezone.now() - timedelta(days=31))
        Impression.objects.filter(pk=imp.pk).update(shown_at=timezone.now() - timedelta(days=31))
        back = self.feed(size=1)
        self.assertEqual(back.items[0].user.pk, target.pk)
        again = back.items[0].impression
        self.assertEqual(again.policy, policy.RESURFACE)
        self.assertEqual(again.appearance, 1)
        self.assertNotEqual(again.media_id, imp.media_id)

    @override_settings(FEED_EXPLORE_RATE=1.0)
    def test_random_slots_log_an_exact_propensity(self):
        page = self.feed(size=4)
        for imp in Impression.objects.filter(request_id=page.request_id):
            self.assertEqual(imp.policy, policy.EXPLORE)
            self.assertAlmostEqual(imp.propensity, 1.0 / 12, places=6)

    def test_empty_pool_gives_an_empty_page(self):
        lonely = make_user("seule", "F")
        Block.objects.bulk_create([Block(blocker=lonely, blocked=user) for user in self.men])
        self.assertEqual(services.build_feed(lonely, size=5, rng=self.rng).items, [])


@override_settings(FEED_EXPLORE_RATE=0.0, ASYNC_JOBS=False, VECTOR_DIM=32)
class SwipeTests(TestCase):
    def setUp(self):
        self.a, self.b = make_user("awa", "F"), make_user("kofi", "M")
        self.rng = np.random.default_rng(2)

    def shown(self, viewer):
        return services.build_feed(viewer, size=1, rng=self.rng).items[0].impression

    def test_like_records_decision_state_and_counters(self):
        imp = self.shown(self.a)
        result = services.record_swipe(self.a, imp.pk, "like", dwell_ms=4200)
        imp.refresh_from_db()
        self.assertEqual((imp.decision, imp.dwell_ms), ("like", 4200))
        self.assertTrue(Like.objects.filter(liker=self.a, liked=self.b, action="like").exists())
        self.assertFalse(result.matched)
        self.assertEqual(ProfileStats.objects.get(user=self.b).likes_received, 1)
        self.assertEqual(Event.objects.filter(type="swipe", user=self.a).count(), 1)

    def test_reciprocal_likes_create_exactly_one_match(self):
        services.record_swipe(self.a, self.shown(self.a).pk, "like")
        result = services.record_swipe(self.b, self.shown(self.b).pk, "like")
        self.assertTrue(result.matched)
        self.assertEqual(Match.objects.count(), 1)
        match = Match.objects.get()
        self.assertLess(match.user_a_id, match.user_b_id)

    def test_pass_does_not_match(self):
        services.record_swipe(self.a, self.shown(self.a).pk, "like")
        self.assertFalse(services.record_swipe(self.b, self.shown(self.b).pk, "pass").matched)
        self.assertEqual(Match.objects.count(), 0)

    def test_replaying_the_same_swipe_is_harmless(self):
        imp = self.shown(self.a)
        services.record_swipe(self.a, imp.pk, "like")
        services.record_swipe(self.a, imp.pk, "like")
        self.assertEqual(ProfileStats.objects.get(user=self.b).likes_received, 1)
        self.assertEqual(Event.objects.filter(type="swipe").count(), 1)

    def test_a_different_decision_on_the_same_impression_is_refused(self):
        imp = self.shown(self.a)
        services.record_swipe(self.a, imp.pk, "like")
        with self.assertRaises(services.FeedError) as ctx:
            services.record_swipe(self.a, imp.pk, "pass")
        self.assertEqual(ctx.exception.code, "already_decided")

    def test_cannot_swipe_someone_elses_impression_or_use_a_bad_decision(self):
        imp = self.shown(self.a)
        with self.assertRaises(services.FeedError) as ctx:
            services.record_swipe(self.b, imp.pk, "like")
        self.assertEqual(ctx.exception.status, 404)
        with self.assertRaises(services.FeedError):
            services.record_swipe(self.a, imp.pk, "super")


@override_settings(FEED_EXPLORE_RATE=0.0, ASYNC_JOBS=False, VECTOR_DIM=32)
class ApiTests(TestCase):
    def setUp(self):
        self.user = make_user("awa", "F")
        for i in range(6):
            make_user(f"m{i}", "M")
        self.client = Client()

    def post(self, url, body):
        return self.client.post(url, json.dumps(body), content_type="application/json")

    def test_anonymous_requests_are_refused_in_the_contract_format(self):
        for url in ("/feed/", "/feed/swipes/", "/events/"):
            response = self.client.get(url) if url == "/feed/" else self.post(url, {})
            self.assertEqual(response.status_code, 401)
            self.assertEqual(response.json()["error"]["code"], "not_authenticated")

    def test_feed_then_swipe(self):
        self.client.force_login(self.user)
        data = self.client.get("/feed/?size=3").json()
        self.assertEqual(len(data["items"]), 3)
        item = data["items"][0]
        self.assertIn("impression_id", item)
        self.assertFalse(item["super_liked_you"])
        self.assertEqual(item["profile"]["media"][0]["kind"], "video")
        self.assertIn("thumbnail_url", item["profile"]["media"][0])
        swipe = self.post("/feed/swipes/", {"impression_id": item["impression_id"], "decision": "like"})
        self.assertEqual(swipe.status_code, 200)
        self.assertFalse(swipe.json()["matched"])

    def test_validation_errors(self):
        self.client.force_login(self.user)
        self.assertEqual(self.client.get("/feed/?size=0").status_code, 422)
        self.assertEqual(self.client.get("/feed/?size=abc").status_code, 422)
        self.assertEqual(self.post("/feed/swipes/", {"impression_id": "x", "decision": "like"}).status_code, 422)
        self.assertEqual(self.post("/feed/swipes/", {"impression_id": 999, "decision": "like"}).status_code, 404)
        self.assertEqual(self.client.delete("/feed/").status_code, 405)

    def test_preferences_round_trip(self):
        self.client.force_login(self.user)
        Filiere.objects.create(name="Physique", slug="fast-physique")
        response = self.client.put("/feed/preferences/", json.dumps({"age_min": 20, "age_max": 28, "filieres": ["fast-physique"]}), content_type="application/json")
        self.assertEqual(response.json(), {"age_min": 20, "age_max": 28, "only_verified": False, "filieres": ["fast-physique"]})
        bad = self.client.put("/feed/preferences/", json.dumps({"age_min": 30, "age_max": 20}), content_type="application/json")
        self.assertEqual(bad.status_code, 422)

    def test_entitlements_endpoint_is_registered(self):
        self.client.force_login(self.user)
        response = self.client.get("/feed/entitlements/")
        self.assertEqual(response.status_code, 200)

    def test_the_gender_rule_cannot_be_changed_from_the_app(self):
        self.client.force_login(self.user)
        # awa est une fille : même en réclamant des filles, elle ne voit que des garçons
        self.client.put("/feed/preferences/", json.dumps({"interested_in": "F"}), content_type="application/json")
        data = self.client.get("/feed/?size=5").json()
        self.assertTrue(data["items"])
        self.assertNotIn("interested_in", self.client.get("/feed/preferences/").json())

    def test_events_are_idempotent(self):
        self.client.force_login(self.user)
        batch = {"events": [{"event_id": str(uuid.uuid4()), "type": "session_start", "occurred_at": timezone.now().isoformat()}]}
        first, second = self.post("/events/", batch).json(), self.post("/events/", batch).json()
        self.assertEqual((first["accepted"], first["duplicates"]), (1, 0))
        self.assertEqual((second["accepted"], second["duplicates"]), (0, 1))
        self.assertEqual(Event.objects.filter(type="session_start").count(), 1)

    def test_block_and_report(self):
        self.client.force_login(self.user)
        other = User.objects.get(username="m0")
        self.assertEqual(self.post("/feed/block/", {"user_id": other.pk}).status_code, 200)
        self.assertTrue(Block.objects.filter(blocker=self.user, blocked=other).exists())
        self.assertEqual(self.post("/feed/report/", {"user_id": other.pk, "reason": "fake"}).status_code, 201)
        self.assertEqual(self.post("/feed/report/", {"user_id": other.pk, "reason": "xx"}).status_code, 422)
        self.assertEqual(self.post("/feed/block/", {"user_id": self.user.pk}).status_code, 422)


PLENTY = {
    "medium": {"rewinds_per_day": 1, "super_likes_per_day": 1, "boosts_per_month": 1},
    "premium": {"rewinds_per_day": None, "super_likes_per_day": 5, "boosts_per_month": 1},
}


@override_settings(FEED_EXPLORE_RATE=0.0, ASYNC_JOBS=False, VECTOR_DIM=32, FEED_ENTITLEMENTS=PLENTY)
class SuperLikeRewindBoostTests(TestCase):
    def setUp(self):
        self.a, self.b, self.c = make_user("awa", "F"), make_user("kofi", "M"), make_user("komla", "M")
        self.rng = np.random.default_rng(5)

    def shown(self, viewer, size=1):
        return services.build_feed(viewer, size=size, rng=self.rng).items

    # Super like
    def test_super_like_counts_as_a_like_and_uses_the_daily_quota(self):
        first, second = self.shown(self.a, 2)
        services.record_swipe(self.a, first.impression.pk, "super_like")
        imp = Impression.objects.get(pk=first.impression.pk)
        self.assertEqual(imp.decision, "super_like")
        self.assertTrue(Like.objects.filter(liker=self.a, liked=first.user, action="like").exists())
        self.assertEqual(SuperLike.objects.filter(sender=self.a).count(), 1)
        with self.assertRaises(services.FeedError) as ctx:  # quota de 1 par jour
            services.record_swipe(self.a, second.impression.pk, "super_like")
        self.assertEqual((ctx.exception.code, ctx.exception.status), ("entitlement_required", 403))
        self.assertFalse(Impression.objects.get(pk=second.impression.pk).decision)  # la carte n'a pas été consommée

    def test_replaying_a_super_like_does_not_spend_another(self):
        item = self.shown(self.a)[0]
        services.record_swipe(self.a, item.impression.pk, "super_like")
        services.record_swipe(self.a, item.impression.pk, "super_like")
        self.assertEqual(SuperLike.objects.filter(sender=self.a).count(), 1)

    def test_the_receiver_sees_the_super_liker_first_and_flagged(self):
        item = self.shown(self.b)[0]
        services.record_swipe(self.b, item.impression.pk, "super_like")
        for other in (make_user(f"f{i}", "F") for i in range(8)):
            pass
        page = services.build_feed(item.user, size=5, rng=self.rng)
        self.assertEqual(page.items[0].user.pk, self.b.pk)
        self.assertTrue(page.items[0].super_liked_you)
        self.assertEqual(page.items[0].impression.policy, "priority")

    def test_mutual_super_like_makes_a_match(self):
        a_item = self.shown(self.a)[0]
        services.record_swipe(self.a, a_item.impression.pk, "like")
        b_item = next(i for i in self.shown(a_item.user) if i.user.pk == self.a.pk)
        self.assertTrue(services.record_swipe(a_item.user, b_item.impression.pk, "super_like").matched)

    # Retour
    def test_rewind_restores_the_profile_and_gives_the_super_like_back(self):
        item = self.shown(self.a)[0]
        services.record_swipe(self.a, item.impression.pk, "super_like")
        back = services.rewind(self.a)
        self.assertEqual(back.user.pk, item.user.pk)
        self.assertEqual(back.impression.pk, item.impression.pk)
        self.assertFalse(Impression.objects.get(pk=item.impression.pk).decision)
        self.assertFalse(Like.objects.filter(liker=self.a, liked=item.user).exists())
        self.assertEqual(SuperLike.objects.count(), 0)
        self.assertEqual(ProfileStats.objects.get(user=item.user).likes_received, 0)
        # on peut redécider autrement
        self.assertFalse(services.record_swipe(self.a, item.impression.pk, "pass").matched)

    def test_rewind_only_the_last_swipe_and_only_when_recent(self):
        with self.assertRaises(services.FeedError) as ctx:
            services.rewind(self.a)
        self.assertEqual(ctx.exception.code, "nothing_to_rewind")
        item = self.shown(self.a)[0]
        services.record_swipe(self.a, item.impression.pk, "pass", now=timezone.now() - timedelta(minutes=30))
        with self.assertRaises(services.FeedError):
            services.rewind(self.a)

    def test_a_like_that_made_a_match_cannot_be_rewound(self):
        a_item = self.shown(self.a)[0]
        services.record_swipe(self.a, a_item.impression.pk, "like")
        b_item = next(i for i in self.shown(a_item.user) if i.user.pk == self.a.pk)
        services.record_swipe(a_item.user, b_item.impression.pk, "like")
        with self.assertRaises(services.FeedError) as ctx:
            services.rewind(a_item.user)
        self.assertEqual(ctx.exception.code, "cannot_rewind_match")

    def test_rewind_quota_follows_the_plan(self):
        first, second = self.shown(self.a, size=2)
        services.record_swipe(self.a, first.impression.pk, "pass")
        self.assertEqual(services.rewind(self.a).impression.pk, first.impression.pk)
        with self.assertRaises(services.FeedError) as ctx:
            services.rewind(self.a)
        self.assertEqual(ctx.exception.code, "entitlement_required")

        Subscription.objects.create(user=self.a, plan="premium")
        services.record_swipe(self.a, second.impression.pk, "pass")
        self.assertEqual(services.rewind(self.a).impression.pk, second.impression.pk)

    # Boost
    def test_boost_starts_once_and_follows_the_monthly_quota(self):
        boost = services.activate_boost(self.a)
        self.assertGreater(boost.ends_at, timezone.now())
        with self.assertRaises(services.FeedError) as ctx:
            services.activate_boost(self.a)
        self.assertEqual(ctx.exception.code, "boost_active")
        later = timezone.now() + timedelta(hours=2)
        with self.assertRaises(services.FeedError) as ctx:  # 1 boost par mois au plan gratuit
            services.activate_boost(self.a, now=later)
        self.assertEqual(ctx.exception.code, "entitlement_required")

    def test_a_boosted_profile_is_flagged_in_the_journal(self):
        services.activate_boost(self.b)
        page = services.build_feed(self.a, size=2, rng=self.rng)
        flags = {i.impression.shown_id: i.impression.boosted for i in page.items}
        self.assertTrue(flags[self.b.pk])
        self.assertFalse(flags[self.c.pk])

    def test_entitlements_summary(self):
        data = services.entitlements_for(self.a)
        self.assertEqual(data["plan"], "medium")
        self.assertEqual(data["super_likes"], {"limit": 1, "remaining": 1})
        self.assertIsNone(data["boost"]["active_until"])
        services.activate_boost(self.a)
        self.assertIsNotNone(services.entitlements_for(self.a)["boost"]["active_until"])
