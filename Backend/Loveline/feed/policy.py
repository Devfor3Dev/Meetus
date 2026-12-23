"""
Logique du feed : ça gère les profils qu'on va montrer, leur ordre de passage et leurs chances d'apparaître.

Bon, il y a trois trucs à retenir ici :

1. Une petite part des places (`explore_rate`) est choisie au hasard parmi les profils compatibles.
C'est le seul moyen d'avoir des données qui ne sont pas biaisées par l'algo actuel : si on montre uniquement ce que le modèle pense être bon,
il ne verra pas ses propres erreurs.
Sur ces places-là, on connaît la probabilité d'affichage exacte (`explore_rate / n`),
ce qui vous permettra plus tard d'évaluer un nouveau modèle sur les anciennes données.

2. Si quelqu'un a passé un profil, on peut le lui remontrer plus tard avec une autre photo ou vidéo, en espaçant de plus en plus les fois.

3. On affiche toujours les vidéos avant les photos.
"""

from __future__ import annotations

from collections.abc import Sequence
from dataclasses import dataclass
from datetime import datetime, timedelta

import numpy as np

RANKED = "ranked"
EXPLORE = "explore"
RESURFACE = "resurface"
PRIORITY = "priority"


def opposite_gender(gender: str) -> str | None:
    """Retourne None si le genre n'est pas
    renseigné ; la personne n'a alors accès à aucun profil, et personne ne la voit."""
    return {"M": "F", "F": "M"}.get(gender)


def explore_flags(size: int, rate: float, rng: np.random.Generator) -> list[bool]:
    """Pour chaque place du fil : True si elle est tirée au hasard."""
    if size < 1:
        raise ValueError("size doit être >= 1")
    if not 0.0 <= rate <= 1.0:
        raise ValueError("rate doit être dans [0, 1]")
    return [bool(x) for x in rng.random(size) < rate]


def explore_propensity(rate: float, n_eligible: int) -> float:
    """Probabilité qu'un profil donné soit montré sur une place tirée au hasard."""
    if n_eligible < 1:
        raise ValueError("n_eligible doit être >= 1")
    return rate / n_eligible


def pick_explore(eligible: Sequence[int], exclude: set[int], n: int, rng: np.random.Generator) -> list[int]:
    """`n` profils tirés uniformément et sans remise parmi ceux qui restent."""
    pool = [u for u in eligible if u not in exclude]
    if n <= 0 or not pool:
        return []
    picked = rng.choice(len(pool), size=min(n, len(pool)), replace=False)
    return [pool[int(i)] for i in picked]


def compose(ranked: Sequence[int], explore: Sequence[int], flags: Sequence[bool]) -> list[tuple[int, str]]:
    """
    Construit le feed place par place : si c'est un slot « hasard », on pioche dans les profils aléatoires,
    sinon on prend le suivant dans la liste classée.
    Si une des deux listes se vide, on complète avec l'autre (sans mettre de doublons).
    """

    ranked_iter, explore_iter = iter(ranked), iter(explore)
    seen: set[int] = set()
    out: list[tuple[int, str]] = []

    def take(it, label: str) -> bool:
        for uid in it:
            if uid not in seen:
                seen.add(uid)
                out.append((uid, label))
                return True
        return False

    for flag in flags:
        first, label_first, second, label_second = (
            (explore_iter, EXPLORE, ranked_iter, RANKED) if flag else (ranked_iter, RANKED, explore_iter, EXPLORE)
        )
        if not take(first, label_first):
            take(second, label_second)
    return out


# --- Deuxièmes chances -----------------------------------------------------------------------


def resurface_gap(appearances: int, base_days: int) -> timedelta:
    """
    Calcule le temps d'attente avant de remontrer un profil déjà passé : on part du délai de base,
    ensuite on double, puis on quadruple, etc. `appearances` correspond au nombre de fois où on l'a déjà affiché (>= 1).
    """

    if appearances < 1:
        raise ValueError("appearances doit être >= 1")
    return timedelta(days=base_days * 2 ** (appearances - 1))


def resurface_due(
    *,
    appearances: int,
    last_decided_at: datetime,
    now: datetime,
    base_days: int,
    max_appearances: int,
) -> bool:
    """
    Vérifie si un profil déjà passé peut revenir dans le feed.
    C'est bon tant qu'on n'a pas atteint `max_appearances` et que le délai depuis le dernier swipe est passé (par contre, un profil déjà liké ne revient pas).
    """

    if appearances >= max_appearances:
        return False
    return now - last_decided_at >= resurface_gap(appearances, base_days)


# Ordre des médias


@dataclass(frozen=True)
class MediaRef:
    id: int
    kind: str  # "video" ou "photo"
    position: int


def ordered_media(appearances: int, media: Sequence[MediaRef]) -> list[MediaRef]:
    
    """
    L'ordre dans lequel l'app doit afficher les médias.
    
    On met les vidéos en premier et les photos après (en gros `vidéos + photos`).
    Au tout premier affichage, On vois  la première vidéo.
    Si la personne swipe à gauche, au passage suivant on décale au média d'après : avec une seule vidéo par exemple,
    le 2e passage commence sur la première photo, le 3e sur la deuxième photo, etc.
    Bref, on évite de remontrer deux fois le même truc en premier, et le reste de la liste suit derrière.
    """
    


    base = sorted(media, key=lambda m: (m.kind != "video", m.position, m.id))
    if not base:
        return []
    start = appearances % len(base)
    lead = base[start]
    rest = [m for m in base if m.id != lead.id]
    return [lead, *rest]
