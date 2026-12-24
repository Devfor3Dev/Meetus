"""
Construit le dataset d'entraînement avec Pandas à partir des logs d'affichage.

Vous reprenez directement les features enregistrées au moment où l'élément a été affiché.
Comme vous ne les recalculez pas après coup, le modèle s'entraîne sur l'état exact qu'avait
le serveur en prod (pas de biais ni de data leakage).
"""

from __future__ import annotations

import hashlib
import io
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import datetime

import pandas as pd

from intelligence.ranking import FEATURES_VERSION
from intelligence.training import SwipeRow

SCHEMA_VERSION = 1
FEATURE_COLUMNS = ("cosine", "cosine_reverse", "interests", "same_filiere", "views", "likes_received", "exposure", "popularity")


@dataclass(frozen=True)
class TrainingRow:
    impression_id: int
    viewer_id: int
    shown_id: int
    shown_at: datetime
    policy: str
    propensity: float | None
    position: int
    features: dict
    liked: bool


def usable(row: TrainingRow) -> bool:
    f = row.features
    return f.get("v") == FEATURES_VERSION and all(k in f for k in FEATURE_COLUMNS)


def clean(rows: Sequence[TrainingRow]) -> tuple[list[TrainingRow], int]:
    """Garde les lignes exploitables, triées de la plus ancienne à la plus récente. Retourne aussi le nombre écartées."""
    kept = sorted((r for r in rows if usable(r)), key=lambda r: (r.shown_at, r.impression_id))
    return kept, len(rows) - len(kept)


def time_split(rows: Sequence[TrainingRow], validation_fraction: float = 0.2) -> tuple[list[TrainingRow], list[TrainingRow]]:
    """
    Split chronologique : vous entraînez sur les données les plus anciennes et vous testez sur les plus récentes.
    Le cut se fait sur une date. Par contre, si vous deviez le faire sur l'index, deux lignes du même timestamp risqueraient de finir des deux côtés (data leakage).
    """

    if not 0.0 < validation_fraction < 1.0:
        raise ValueError("validation_fraction doit être dans ]0, 1[")
    ordered = sorted(rows, key=lambda r: (r.shown_at, r.impression_id))

    if len(ordered) < 2:
        return list(ordered), []

    cut = ordered[int(len(ordered) * (1.0 - validation_fraction))].shown_at
    train = [r for r in ordered if r.shown_at < cut]
    valid = [r for r in ordered if r.shown_at >= cut]

    return train, valid


def to_swipe_rows(rows: Sequence[TrainingRow]) -> list[SwipeRow]:
    return [SwipeRow(float(r.features["cosine"]), float(r.features["interests"]), bool(r.features["same_filiere"]), r.liked) for r in rows]


def unbiased(rows: Sequence[TrainingRow]) -> list[TrainingRow]:
    """Les places tirées au hasard : seules données non influencées par le classement du moment."""
    return [r for r in rows if r.policy == "explore"]


def to_frame(rows: Sequence[TrainingRow]) -> pd.DataFrame:
    records = [
        {
            "impression_id": r.impression_id, "viewer_id": r.viewer_id, "shown_id": r.shown_id,

            "shown_at": r.shown_at.isoformat(), "policy": r.policy, "propensity": r.propensity, "position": r.position,

            **{k: r.features[k] for k in FEATURE_COLUMNS}, "label": int(r.liked),
        }
        for r in rows
    ]
    columns = ["impression_id", "viewer_id", "shown_id", "shown_at", "policy", "propensity", "position", *FEATURE_COLUMNS, "label"]
    return pd.DataFrame(records, columns=columns)


def manifest(frame: pd.DataFrame, *, dropped: int = 0) -> dict:
    """
    Métadonnées d'un dataset : ça permet de savoir avec quelles données vous avez entraîné un modèle pour pouvoir le reproduire.
    Vous calculez le hash sur le contenu brut trié (en CSV). On s'en fout du format du fichier final, ça marche même si vous changez d'extension.
    """

    canonical = frame.sort_values("impression_id").to_csv(index=False).encode()
    return {
        "schema_version": SCHEMA_VERSION,

        "features_version": FEATURES_VERSION,

        "rows": int(len(frame)),

        "dropped_unusable": int(dropped),

        "positive_rate": round(float(frame["label"].mean()), 5) if len(frame) else None,

        "explore_rows": int((frame["policy"] == "explore").sum()) if len(frame) else 0,

        "from": frame["shown_at"].min() if len(frame) else None,

        "to": frame["shown_at"].max() if len(frame) else None,

        "columns": list(frame.columns),

        "sha256": hashlib.sha256(canonical).hexdigest(),
    }


def write(frame: pd.DataFrame, path: str) -> str:
    """
    On sauvegarde en Parquet si pyarrow est là, sinon on va utiliser du CSV compressé dans ce cas. Renvoie le chemin du fichier créé.
    """
    try:
        import pyarrow  # noqa: F401

        out = path if path.endswith(".parquet") else path + ".parquet"
        frame.to_parquet(out, index=False)

    except ImportError:
        out = path if path.endswith(".csv.gz") else path + ".csv.gz"
        frame.to_csv(out, index=False, compression="gzip")

    return out
