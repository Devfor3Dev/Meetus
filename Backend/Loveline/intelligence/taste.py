"""Vecteur de goût d'une personne, recalculé à partir de ses derniers swipes."""
from __future__ import annotations

from django.conf import settings

from . import selectors, vectors
from .models import TasteVector

WINDOW = 30  # derniers likes et derniers passes pris en compte


def _vector_of(user) -> "vectors.np.ndarray":
    stored = getattr(user, "profile_vector", None)
    tokens = [i.slug or i.name for i in user.interests.all()]
    return selectors.vector_for(
        bytes(stored.vector) if stored else None,
        stored.dim if stored else None,
        tokens,
        user.pk,
        settings.VECTOR_DIM,
    )


def refresh_taste_vector(user_id: int) -> None:
    """Ajuste le vecteur de profil après un swipe : les likes rapprochent, les passes éloignent.

    Voir `feed.services.record_swipe`.
    """
    from django.contrib.auth import get_user_model

    from feed.models import Impression

    User = get_user_model()
    viewer = User.objects.select_related("profile_vector").prefetch_related("interests").get(pk=user_id)

    recent = {"like": [], "dislike": []}
    for decision in recent:
        recent[decision] = list(
            Impression.objects.filter(viewer=viewer, decision=decision)
            .order_by("-decided_at")
            .values_list("shown_id", flat=True)[:WINDOW]
        )
    shown_ids = set(recent["like"]) | set(recent["dislike"])
    if not shown_ids:
        return

    people = {
        u.pk: _vector_of(u)
        for u in User.objects.filter(pk__in=shown_ids).select_related("profile_vector").prefetch_related("interests")
    }
    liked = [people[i] for i in recent["like"] if i in people]
    passed = [people[i] for i in recent["dislike"] if i in people]
    taste = vectors.taste_vector(_vector_of(viewer), liked, passed)
    TasteVector.objects.update_or_create(
        user=viewer,
        defaults={"vector": vectors.to_bytes(taste), "dim": int(taste.shape[0]), "swipes_used": len(liked) + len(passed)},
    )
