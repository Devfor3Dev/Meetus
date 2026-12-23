"""
Requêtes en base pour le feed : ça filtre les profils qu'on écarte, ceux qui peuvent revenir, et les candidats qu'on garde.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta

from django.contrib.auth import get_user_model
from django.db.models import Count, Exists, Max, OuterRef, Prefetch, Q

from analytics.models import Event
from likes.models import Like
from subscriptions.models import Subscription
from users.models import ProfileMedia

from . import policy
from .models import Block, Boost, Impression, Preference, SuperLike

User = get_user_model()


def get_or_create_preference(user) -> Preference:
    pref, _ = Preference.objects.get_or_create(user=user)
    return pref


def blocked_ids(user) -> set[int]:
    pairs = Block.objects.filter(Q(blocker=user) | Q(blocked=user)).values_list("blocker_id", "blocked_id")
    return {i for pair in pairs for i in pair} - {user.pk}


def decisions(user) -> dict[int, str]:
    """
    L'état actuel : profil -> "like" ou "dislike". Un like peut être remplacé par un dislike, et inversement.
    """
    return dict(Like.objects.filter(liker=user).values_list("liked_id", "action"))


@dataclass(frozen=True)
class History:
    appearances: int
    last_decided_at: datetime | None


def histories(viewer, shown_ids: set[int]) -> dict[int, History]:
    """
    Combien de fois chaque profil a été montré à cet utilisateur, et à quel moment il a swipé pour la dernière fois.
    """
    if not shown_ids:
        return {}
    rows = (
        Impression.objects.filter(viewer=viewer, shown_id__in=shown_ids)
        .values("shown_id")
        .annotate(n=Count("id"), last=Max("decided_at"))
    )
    return {r["shown_id"]: History(r["n"], r["last"]) for r in rows}


def in_flight_ids(viewer, now: datetime, minutes: int) -> set[int]:
    """
    Les profils affichés il y a peu sans swipe : ils sont sûrement déjà chargés dans le cache de l'app ou en cours d'affichage chez l'utilisateur
    (voilà les conséquences quand on a des téls fake made in China ou des iPhone, hein !).
    """

    since = now - timedelta(minutes=minutes)
    return set(
        Impression.objects.filter(viewer=viewer, shown_at__gte=since, decision="").values_list("shown_id", flat=True)
    )


def load_pool(viewer, pref: Preference, exclude: set[int], limit: int):
    """
    Les candidats qu'on récupère après le premier tri en SQL : des testiculards et djandjou avec un profil complet, au moins une photo ou vidéo prête, et qui collent à l'âge et au genre recherchés.
    Pour le reste (vérifier si eux aussi veulent voir notre utilisateur), on gère ça juste après en Python avec `mutually_eligible`.
    """

    wanted = policy.opposite_gender(viewer.gender)
    if wanted is None:
        return User.objects.none()  # genre non renseigné : aucun profil
    qs = (
        User.objects.filter(
            is_active=True,
            profile_complete=True,
            age__isnull=False,
            gender=wanted,
            age__gte=pref.age_min,
            age__lte=pref.age_max,
        )

        # On utilise `Exists` au lieu d'une jointure : si on met un `DISTINCT`, PostgreSQL bloque le tri aléatoire (`ORDER BY RANDOM()`).

        .filter(Exists(ProfileMedia.objects.filter(user=OuterRef("pk"), status=ProfileMedia.Status.READY)))
        .exclude(pk__in=exclude | {viewer.pk})
    )
    if pref.only_verified:
        qs = qs.filter(verification_status=User.Verification.APPROVED)
    filiere_ids = list(pref.filieres.values_list("pk", flat=True))
    if filiere_ids:
        qs = qs.filter(filiere_id__in=filiere_ids)
    return (
        qs.select_related("filiere", "profile_vector", "taste_vector", "feed_stats", "feed_preference")
        .prefetch_related(
            "interests",
            Prefetch("media", queryset=ProfileMedia.objects.filter(status=ProfileMedia.Status.READY), to_attr="ready_media"),
        )
        .order_by("?")[:limit]
    )


def _pool_query(**filters):
    return (
        User.objects.filter(is_active=True, profile_complete=True, age__isnull=False, **filters)
        .filter(Exists(ProfileMedia.objects.filter(user=OuterRef("pk"), status=ProfileMedia.Status.READY)))
        .select_related("filiere", "profile_vector", "taste_vector", "feed_stats", "feed_preference")
        .prefetch_related(
            "interests",
            Prefetch("media", queryset=ProfileMedia.objects.filter(status=ProfileMedia.Status.READY), to_attr="ready_media"),
        )
    )


def load_specific(ids: set[int]):
    """
    Récupère des profils précis (ceux qui ont envoyé un super like), même s'ils n'avaient pas été pris en compte dans le tirage aléatoire du feed.
    """
    return list(_pool_query(pk__in=ids)) if ids else []


def plan_of(user, now: datetime) -> str:
    """
    L'abonnement actif de l'utilisateur : on prend le dernier qui n'est pas encore expiré, sinon il reste sur le plan gratuit.
    """

    sub = (
        Subscription.objects.filter(user=user, start_date__lte=now)
        .filter(Q(end_date__isnull=True) | Q(end_date__gt=now))
        .order_by("-start_date")
        .first()
    )
    return sub.plan if sub else Subscription.Plan.MEDIUM


def active_boost(user, now: datetime):
    return Boost.objects.filter(user=user, started_at__lte=now, ends_at__gt=now).order_by("-ends_at").first()


def active_boost_ids(now: datetime, among: set[int]) -> set[int]:
    if not among:
        return set()
    return set(Boost.objects.filter(user_id__in=among, started_at__lte=now, ends_at__gt=now).values_list("user_id", flat=True))


def super_likers_pending(viewer, decided: set[int]) -> list[int]:
    """
    Les profils qui ont envoyé un super like à cet utilisateur et qui attendent encore une réponse, classés du plus récent au plus ancien.
    """

    ids = list(SuperLike.objects.filter(receiver=viewer).order_by("-created_at").values_list("sender_id", flat=True))
    return [i for i in ids if i not in decided]


def day_start(now: datetime) -> datetime:
    return now.replace(hour=0, minute=0, second=0, microsecond=0)


def month_start(now: datetime) -> datetime:
    return now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)


def usage(user, now: datetime) -> dict[str, int]:
    """
    Ce que l'utilisateur a déjà consommé : ses super likes et retours d'aujourd'hui (en heure UTC, donc l'heure du Togo), et ses boosts du mois.
    """
    return {
        "super_likes_today": SuperLike.objects.filter(sender=user, created_at__gte=day_start(now)).count(),
        "rewinds_today": Event.objects.filter(user=user, type="rewind", received_at__gte=day_start(now)).count(),
        "boosts_this_month": Boost.objects.filter(user=user, started_at__gte=month_start(now)).count(),
    }
