"""
Les cas d'usage du swipe : le feed, le swipe, le retour, le super like, le boost, le blocage et le signalement.

Toute la logique de décision est gérée ailleurs : dans `policy.py`, `entitlements.py` et dans `intelligence` pour le classement.
Ici, on se contente de charger les données, d'appliquer ces règles et d'écrire dans les logs.
"""

from __future__ import annotations

import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta

import numpy as np
from django.conf import settings
from django.contrib.auth import get_user_model
from django.db import IntegrityError, transaction
from django.db.models import F
from django.utils import timezone

from analytics import recorder
from intelligence import selectors as ml_selectors
from intelligence.eligibility import Preferences, Profile, age_on
from intelligence.feed_assembly import Entry, eligible_entries
from intelligence.ranking import Person, rank, score_candidate
from Loveline.jobs import run_later
from likes.models import Like

from . import entitlements, policy, selectors
from .models import Block, Boost, Impression, Match, ProfileStats, Report, SuperLike

User = get_user_model()

SUPER = "super_like"
# décision de l'API -> (action enregistrée dans likes.Like, valeur enregistrée sur l'impression)
DECISIONS = {
    "like": (Like.Action.LIKE, "like"),
    "pass": (Like.Action.DISLIKE, "dislike"),
    SUPER: (Like.Action.LIKE, SUPER),
}
POSITIVE = {"like", SUPER}


class FeedError(Exception):
    def __init__(self, code: str, message: str, status: int = 400) -> None:
        super().__init__(message)
        self.code, self.message, self.status = code, message, status


@dataclass
class FeedItem:
    impression: Impression
    user: object
    media: list
    super_liked_you: bool = False


@dataclass
class FeedPage:
    request_id: uuid.UUID
    items: list[FeedItem]


#  Droits d'usage


def _limits(user, now: datetime):
    return entitlements.limits_for(selectors.plan_of(user, now), settings.FEED_ENTITLEMENTS)


def entitlements_for(user, now: datetime | None = None) -> dict:
    """
    Ce que l'utilisateur a le droit de faire et ce qu'il lui reste comme quota, pour griser les boutons ou afficher les compteurs dans l'app.
    """

    now = now or timezone.now()
    plan = selectors.plan_of(user, now)
    limits = entitlements.limits_for(plan, settings.FEED_ENTITLEMENTS)
    used = selectors.usage(user, now)
    boost = selectors.active_boost(user, now)
    return {
        "plan": plan,
        "rewind": {
            "allowed": entitlements.allowed(limits.rewinds_per_day, used["rewinds_today"]),
            "limit": limits.rewinds_per_day,
            "remaining": entitlements.remaining(limits.rewinds_per_day, used["rewinds_today"]),
            "window_seconds": settings.FEED_REWIND_WINDOW_SECONDS,
        },
        "super_likes": {
            "limit": limits.super_likes_per_day,
            "remaining": entitlements.remaining(limits.super_likes_per_day, used["super_likes_today"]),
        },
        "boost": {
            "limit": limits.boosts_per_month,
            "remaining": entitlements.remaining(limits.boosts_per_month, used["boosts_this_month"]),
            "minutes": settings.FEED_BOOST_MINUTES,
            "active_until": boost.ends_at.isoformat() if boost else None,
        },
    }


#  Fil

def _profile_of(user, pref) -> Profile:
    wanted = policy.opposite_gender(user.gender)
    min_age, max_age = (pref.age_min, pref.age_max) if pref else (18, 99)
    if user.age is not None:
        age = user.age
    else:
        age = age_on(user.birth_day, timezone.now().date()) if user.birth_day else 0
    return Profile(user.pk, user.gender, age, Preferences(frozenset({wanted} if wanted else ()), min_age, max_age))


def _person_of(user, boosted: bool = False) -> Person:
    tokens = [i.slug or i.name for i in user.interests.all()]
    dim = settings.VECTOR_DIM
    own_row = getattr(user, "profile_vector", None)
    vector = ml_selectors.vector_for(
        bytes(own_row.vector) if own_row else None, own_row.dim if own_row else None, tokens, user.pk, dim
    )
    taste_row = getattr(user, "taste_vector", None)
    taste = taste_row.as_array() if taste_row and taste_row.dim == dim else vector
    stats = getattr(user, "feed_stats", None)
    return Person(
        user_id=user.pk,
        vector=vector,
        taste=taste,
        interests=frozenset(tokens),
        filiere_id=user.filiere_id,
        likes_received=stats.likes_received if stats else 0,
        views=stats.views if stats else 0,
        boosted=boosted,
    )


def _entry_of(user, boosted: bool = False) -> Entry:
    pref = getattr(user, "feed_preference", None)
    return Entry(_profile_of(user, pref), _person_of(user, boosted))


def build_feed(viewer, *, size: int | None = None, now: datetime | None = None, rng: np.random.Generator | None = None) -> FeedPage:
    """
    Construit et enregistre un feed dans les logs.
    Chaque profil affiché devient une `Impression` avec son score, ses features enregistrées, la stratégie qui l'a choisi et sa probabilité d'affichage.

    Les super likes reçus passent tout en haut (stratégie « priority »), et les profils boostés sont mis en avant par le classement.
    """

    now = now or timezone.now()
    rng = rng or np.random.default_rng()
    size = size or settings.FEED_SIZE

    pref = selectors.get_or_create_preference(viewer)
    state = selectors.decisions(viewer)
    liked = {u for u, a in state.items() if a == Like.Action.LIKE}
    passed = {u for u, a in state.items() if a == Like.Action.DISLIKE}

    history = selectors.histories(viewer, passed)
    due: set[int] = set()
    for uid in passed:
        h = history.get(uid)
        # Un "dislike" sans impression est antérieur au journal : on le laisse tranquille.
        if h and h.last_decided_at and policy.resurface_due(
            appearances=h.appearances, last_decided_at=h.last_decided_at, now=now,
            base_days=settings.FEED_RESURFACE_DAYS, max_appearances=settings.FEED_MAX_APPEARANCES,
        ):
            due.add(uid)

    excluded = selectors.blocked_ids(viewer) | liked | (passed - due) | selectors.in_flight_ids(
        viewer, now, settings.FEED_IN_FLIGHT_MINUTES
    )
    users = list(selectors.load_pool(viewer, pref, excluded, settings.FEED_POOL_LIMIT))

    # Ceux qui ont super liké cette personne doivent pouvoir apparaître même si le tirage aléatoire ne les a pas pris.
    super_likers = [u for u in selectors.super_likers_pending(viewer, set(state)) if u not in excluded]
    missing = set(super_likers) - {u.pk for u in users}
    users += [u for u in selectors.load_specific(missing) if u.pk not in excluded]
    by_id = {u.pk: u for u in users}
    boosted_ids = selectors.active_boost_ids(now, set(by_id))

    viewer_full = User.objects.select_related("profile_vector", "taste_vector", "feed_stats", "feed_preference").prefetch_related("interests").get(pk=viewer.pk)
    viewer_entry = _entry_of(viewer_full)
    pool = [_entry_of(u, u.pk in boosted_ids) for u in users]
    eligible = eligible_entries(viewer_entry, pool, excluded)
    persons = {e.person.user_id: e.person for e in eligible}
    if not persons:
        return FeedPage(uuid.uuid4(), [])

    priority_ids = [u for u in super_likers if u in persons][: settings.FEED_PRIORITY_SLOTS]
    rest = {uid: p for uid, p in persons.items() if uid not in priority_ids}
    slots = max(size - len(priority_ids), 0)

    weights, version = ml_selectors.active_affinity_weights()
    composed: list[tuple[int, str]] = [(uid, policy.PRIORITY) for uid in priority_ids]
    scored = {}
    if slots and rest:
        flags = policy.explore_flags(slots, settings.FEED_EXPLORE_RATE, rng)
        ranked = rank(
            viewer_entry.person, list(rest.values()), slots, rng, weights,
            boost_multiplier=settings.BOOST_MULTIPLIER,
        )
        ranked_ids = [s.user_id for s in ranked]
        explore_ids = policy.pick_explore(list(rest), set(ranked_ids), sum(flags), rng)
        composed += policy.compose(ranked_ids, explore_ids, flags)
        scored = {s.user_id: s for s in ranked}
    for uid, _ in composed:
        if uid not in scored:  # place prioritaire ou tirée au hasard : on calcule quand même ses mesures, pour le journal
            scored[uid] = score_candidate(
                viewer_entry.person, persons[uid], weights, rng,
                boost_multiplier=settings.BOOST_MULTIPLIER,
            )

    counts = selectors.histories(viewer, {uid for uid, _ in composed})
    request_id = uuid.uuid4()
    n_eligible = len(persons)
    items: list[FeedItem] = []
    impressions: list[Impression] = []
    super_set = set(super_likers)
    for position, (uid, label) in enumerate(composed):
        user = by_id[uid]
        appearances = counts[uid].appearances if uid in counts else 0
        refs = [policy.MediaRef(m.pk, m.kind, m.position) for m in user.ready_media]
        order = policy.ordered_media(appearances, refs)
        media_by_id = {m.pk: m for m in user.ready_media}
        kind = label if label == policy.PRIORITY else (policy.RESURFACE if uid in due else label)
        s = scored[uid]
        impressions.append(
            Impression(
                request_id=request_id, viewer=viewer, shown=user, media_id=order[0].id if order else None, position=position,
                appearance=appearances, policy=kind, algo_version=version, score=s.score, boosted=uid in boosted_ids,
                propensity=policy.explore_propensity(settings.FEED_EXPLORE_RATE, n_eligible) if kind == policy.EXPLORE else None,
                features=s.features.as_dict() if s.features else {}, shown_at=now,
            )
        )
        items.append(FeedItem(None, user, [media_by_id[m.id] for m in order], uid in super_set))  # type: ignore[arg-type]

    with transaction.atomic():
        created = Impression.objects.bulk_create(impressions)
        shown_ids = [i.shown_id for i in created]
        ProfileStats.objects.bulk_create([ProfileStats(user_id=u) for u in shown_ids], ignore_conflicts=True)
        ProfileStats.objects.filter(user_id__in=shown_ids).update(views=F("views") + 1, updated_at=now)
        ProfileStats.objects.filter(user_id__in=shown_ids, first_shown_at__isnull=True).update(first_shown_at=now)
        recorder.record_server_event(viewer, "feed_request", request_id=request_id, payload={"size": len(created), "pool": n_eligible, "algo": version})
    for item, imp in zip(items, created):
        item.impression = imp
    return FeedPage(request_id, items)


# --- Swipe ----------------------------------------------------------------------------------


@dataclass
class SwipeResult:
    matched: bool
    match_id: int | None = None


def record_swipe(viewer, impression_id: int, decision: str, dwell_ms: int | None = None, now: datetime | None = None) -> SwipeResult:
    """Enregistre un swipe (« like », « pass » ou « super_like »). Idempotent : rejouer le même swipe rend le même résultat.
    Rejouer avec une AUTRE décision est refusé : le journal ne doit pas être réécrit (pour revenir en arrière, il y a `rewind`)."""
    if decision not in DECISIONS:
        raise FeedError("invalid_decision", "La décision doit être 'like', 'pass' ou 'super_like'.", 422)
    action, stored = DECISIONS[decision]
    now = now or timezone.now()

    with transaction.atomic():
        if decision == SUPER:
            # Verrou sur la personne : deux super likes simultanés ne doivent pas dépasser le quota.
            User.objects.select_for_update().get(pk=viewer.pk)
        try:
            imp = Impression.objects.select_for_update().get(pk=impression_id, viewer=viewer)
        except Impression.DoesNotExist as exc:
            raise FeedError("impression_not_found", "Profil introuvable.", 404) from exc
        if imp.decision:
            if imp.decision == stored:
                return SwipeResult(*_match_state(viewer.pk, imp.shown_id))
            raise FeedError("already_decided", "Ce profil a déjà reçu une autre décision.", 409)

        if decision == SUPER:
            limits = _limits(viewer, now)
            used = selectors.usage(viewer, now)["super_likes_today"]
            if not entitlements.allowed(limits.super_likes_per_day, used):
                raise FeedError("entitlement_required", entitlements.denial_message("super_like", limits.super_likes_per_day), 403)
            try:
                SuperLike.objects.create(sender=viewer, receiver_id=imp.shown_id, impression=imp, created_at=now)
            except IntegrityError as exc:  # un seul super like par paire, pour toute la vie du compte
                raise FeedError("already_super_liked", "Tu as déjà envoyé un super like à cette personne.", 409) from exc

        imp.decision, imp.decided_at, imp.dwell_ms = stored, now, dwell_ms
        imp.save(update_fields=["decision", "decided_at", "dwell_ms"])
        Like.objects.update_or_create(liker=viewer, liked_id=imp.shown_id, defaults={"action": action})

        ProfileStats.objects.get_or_create(user_id=imp.shown_id)
        counter = "likes_received" if stored in POSITIVE else "passes_received"
        ProfileStats.objects.filter(user_id=imp.shown_id).update(**{counter: F(counter) + 1})

        matched, match_id = False, None
        if stored in POSITIVE and Like.objects.filter(liker_id=imp.shown_id, liked=viewer, action=Like.Action.LIKE).exists():
            a, b = sorted((viewer.pk, imp.shown_id))
            try:
                match, created = Match.objects.get_or_create(user_a_id=a, user_b_id=b)
            except IntegrityError:  # deux likes simultanés : l'autre transaction l'a créé
                match, created = Match.objects.get(user_a_id=a, user_b_id=b), False
            matched, match_id = True, match.pk
            if created:
                ProfileStats.objects.filter(user_id__in=[a, b]).update(matches=F("matches") + 1)

        recorder.record_server_event(
            viewer, "swipe", request_id=imp.request_id, subject_id=imp.shown_id,
            payload={"decision": decision, "impression_id": imp.pk, "dwell_ms": dwell_ms, "matched": matched},
        )
        transaction.on_commit(lambda: run_later("intelligence.refresh_taste_vector", _refresh_taste, viewer.pk))
    return SwipeResult(matched, match_id)


def _refresh_taste(user_id: int) -> None:
    from intelligence.taste import refresh_taste_vector

    refresh_taste_vector(user_id)


def _match_state(viewer_id: int, other_id: int) -> tuple[bool, int | None]:
    a, b = sorted((viewer_id, other_id))
    match = Match.objects.filter(user_a_id=a, user_b_id=b).first()
    return (match is not None, match.pk if match else None)


# --- Retour ---------------------------------------------------------------------------------


def rewind(viewer, now: datetime | None = None) -> FeedItem:
    """Annule le dernier swipe de la personne et rend le profil, tel qu'il était affiché.

    Règles : le swipe doit être récent (`FEED_REWIND_WINDOW_SECONDS`), et un like qui a donné un match ne s'annule pas
    (l'autre personne a déjà été prévenue). Le quota du jour dépend de l'abonnement. Annuler un super like le rend.
    L'état de la paire revient à ce qu'il était avant : s'il y avait eu un pass lors d'une apparition précédente, il est rétabli."""
    now = now or timezone.now()
    limits = _limits(viewer, now)
    if not entitlements.allowed(limits.rewinds_per_day, selectors.usage(viewer, now)["rewinds_today"]):
        raise FeedError("entitlement_required", entitlements.denial_message("rewind", limits.rewinds_per_day), 403)

    with transaction.atomic():
        imp = (
            Impression.objects.select_for_update()
            .filter(viewer=viewer)
            .exclude(decision="")
            .order_by("-decided_at", "-pk")
            .first()
        )
        window = timedelta(seconds=settings.FEED_REWIND_WINDOW_SECONDS)
        if imp is None or imp.decided_at is None or now - imp.decided_at > window:
            raise FeedError("nothing_to_rewind", "Rien à annuler.", 409)

        undone = imp.decision
        if undone in POSITIVE and _match_state(viewer.pk, imp.shown_id)[0]:
            raise FeedError("cannot_rewind_match", "Ce like a déjà donné un match.", 409)

        previous = (
            Impression.objects.filter(viewer=viewer, shown_id=imp.shown_id)
            .exclude(pk=imp.pk)
            .exclude(decision="")
            .order_by("-decided_at", "-pk")
            .first()
        )
        pair = Like.objects.filter(liker=viewer, liked_id=imp.shown_id)
        if previous:
            pair.update(action=Like.Action.LIKE if previous.decision in POSITIVE else Like.Action.DISLIKE)
        else:
            pair.delete()

        counter = "likes_received" if undone in POSITIVE else "passes_received"
        ProfileStats.objects.filter(user_id=imp.shown_id, **{f"{counter}__gt": 0}).update(**{counter: F(counter) - 1})
        if undone == SUPER:
            SuperLike.objects.filter(impression=imp).delete()  # le super like est rendu

        imp.decision, imp.decided_at, imp.dwell_ms = "", None, None
        imp.save(update_fields=["decision", "decided_at", "dwell_ms"])
        recorder.record_server_event(
            viewer, "rewind", request_id=imp.request_id, subject_id=imp.shown_id,
            payload={"impression_id": imp.pk, "undone": undone},
        )
        transaction.on_commit(lambda: run_later("intelligence.refresh_taste_vector", _refresh_taste, viewer.pk))

    user = selectors.load_specific({imp.shown_id})
    if not user:
        raise FeedError("profile_unavailable", "Ce profil n'est plus disponible.", 409)
    shown = user[0]
    refs = [policy.MediaRef(m.pk, m.kind, m.position) for m in shown.ready_media]
    by_id = {m.pk: m for m in shown.ready_media}
    ordered = [by_id[m.id] for m in policy.ordered_media(imp.appearance, refs)]
    return FeedItem(imp, shown, ordered, SuperLike.objects.filter(sender_id=imp.shown_id, receiver=viewer).exists())


# --- Boost ----------------------------------------------------------------------------------


def activate_boost(user, now: datetime | None = None) -> Boost:
    """Pousse le profil dans les fils des autres pendant `FEED_BOOST_MINUTES`. Un seul boost à la fois, quota mensuel selon l'abonnement."""
    now = now or timezone.now()
    with transaction.atomic():
        User.objects.select_for_update().get(pk=user.pk)
        if selectors.active_boost(user, now):
            raise FeedError("boost_active", "Un boost est déjà en cours.", 409)
        limits = _limits(user, now)
        if not entitlements.allowed(limits.boosts_per_month, selectors.usage(user, now)["boosts_this_month"]):
            raise FeedError("entitlement_required", entitlements.denial_message("boost", limits.boosts_per_month), 403)
        boost = Boost.objects.create(user=user, started_at=now, ends_at=now + timedelta(minutes=settings.FEED_BOOST_MINUTES))
        recorder.record_server_event(user, "boost", payload={"minutes": settings.FEED_BOOST_MINUTES})
    return boost


# --- Blocage et signalement -----------------------------------------------------------------


def block_user(blocker, blocked_id: int) -> None:
    if blocked_id == blocker.pk:
        raise FeedError("invalid_target", "Tu ne peux pas te bloquer toi-même.", 422)
    if not User.objects.filter(pk=blocked_id).exists():
        raise FeedError("user_not_found", "Profil introuvable.", 404)
    Block.objects.get_or_create(blocker=blocker, blocked_id=blocked_id)


def report_user(reporter, reported_id: int, reason: str, details: str = "") -> Report:
    if reason not in Report.Reason.values:
        raise FeedError("invalid_reason", "Motif inconnu.", 422)
    if reported_id == reporter.pk:
        raise FeedError("invalid_target", "Tu ne peux pas te signaler toi-même.", 422)
    if not User.objects.filter(pk=reported_id).exists():
        raise FeedError("user_not_found", "Profil introuvable.", 404)
    return Report.objects.create(reporter=reporter, reported_id=reported_id, reason=reason, details=details[:500])
