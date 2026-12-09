"""Badge affiché à côté du nom : une coche dont la couleur dépend du statut.

Le serveur décide, l'application ne fait que dessiner : personne ne peut s'attribuer le badge de
l'équipe en modifiant son application. Un seul badge par profil, selon cette priorité :
équipe, puis gold, puis premium, puis vérifié.
"""
from __future__ import annotations

from dataclasses import dataclass
from enum import StrEnum


class Badge(StrEnum):
    TEAM = "team"
    GOLD = "gold"
    PREMIUM = "premium"
    VERIFIED = "verified"


@dataclass(frozen=True)
class BadgeInfo:
    kind: Badge
    label: str  # lu par les lecteurs d'écran : la couleur n'est jamais le seul indice


_LABELS = {
    Badge.TEAM: "Équipe Loveline",
    Badge.GOLD: "Abonnement Gold",
    Badge.PREMIUM: "Abonnement Premium",
    Badge.VERIFIED: "Profil vérifié",
}


def resolve(*, is_team_member: bool, plan: str, verified: bool) -> BadgeInfo | None:
    """`plan` : `medium`, `premium` ou `gold` (valeurs de `CustomUser.Status`).

    Question ouverte, à trancher avec le produit : un abonné premium ou gold non vérifié reçoit
    ici le badge de son abonnement, alors qu'une coche se lit comme « identité vérifiée ». Pour
    n'afficher une coche qu'aux profils vérifiés, il suffit d'ajouter `and verified` aux deux lignes."""
    if is_team_member:
        kind = Badge.TEAM
    elif plan == "gold":
        kind = Badge.GOLD
    elif plan == "premium":
        kind = Badge.PREMIUM
    elif verified:
        kind = Badge.VERIFIED
    else:
        return None
    return BadgeInfo(kind, _LABELS[kind])
