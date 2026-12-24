"""Charge les données, exécute la modération et enregistre le verdict.

Les analyseurs distants viennent de `intelligence.registry`; ils n'émettent pas d'appel en test ni en CI.
"""
from __future__ import annotations

import hashlib
import logging

from django.db import IntegrityError, transaction

from . import moderation as m
from .analyzers import DuplicateAnalyzer, QualityAnalyzer
from .media_io import InvalidImage, load_image_safely
from .phash import HashIndex, dhash_with_mirror
from .pipeline import PipelineResult, run
from .contracts import Decision, ImageSubject, TextSubject, Verdict
from .models import ModerationCase, PhotoFingerprint
from .registry import remote_image_analyzers, remote_text_analyzers

log = logging.getLogger(__name__)


def _load_hash_index() -> HashIndex:
    index = HashIndex()
    for owner_id, direct, mirror in PhotoFingerprint.objects.values_list("owner_id", "dhash_hex", "mirror_hex").iterator():
        index.add_many(owner_id, [int(direct, 16), int(mirror, 16)])
    return index


def _store(owner_id, kind, subject_id, sha, result) -> tuple[ModerationCase, bool]:
    """Crée le dossier ou renvoie celui qu'une autre tâche vient d'enregistrer."""
    try:
        with transaction.atomic():
            case = ModerationCase.objects.create(
                owner_id=owner_id,
                subject_kind=kind,
                subject_id=subject_id,
                content_sha256=sha,
                verdict=ModerationCase.Verdict(result.decision.verdict.name.lower()),
                reasons=list(result.decision.reasons),
                signals=result.signals,
            )
            return case, True
    except IntegrityError:
        return ModerationCase.objects.get(subject_kind=kind, subject_id=subject_id, content_sha256=sha), False


def moderate_profile_picture(user_id: int) -> ModerationCase | None:
    from django.contrib.auth import get_user_model

    user = get_user_model().objects.only("id", "profile_picture").get(pk=user_id)
    if not user.profile_picture:
        return None
    with user.profile_picture.open("rb") as handle:
        data = handle.read(10 * 1024 * 1024 + 1)  # Le +1 permet de détecter un fichier trop volumineux.
    sha = hashlib.sha256(data).hexdigest()

    existing = ModerationCase.objects.filter(
        subject_kind="profile_picture", subject_id=str(user_id), content_sha256=sha
    ).first()
    if existing:
        return existing

    try:
        image = load_image_safely(data)
    except InvalidImage as exc:
        # Le fichier est refusé; l'utilisateur peut en envoyer un autre.
        refused = PipelineResult({}, (), Decision(Verdict.REQUEST_CHANGE, (f"invalid_image:{exc}",)))
        return _store(user_id, "profile_picture", str(user_id), sha, refused)[0]

    analyzers = [QualityAnalyzer(), DuplicateAnalyzer(_load_hash_index()), *remote_image_analyzers()]
    result = run(
        ImageSubject(user_id, image), analyzers, require_face=True,
        required_signals={m.EXPLICIT, m.FACE_COUNT},
    )
    case, created = _store(user_id, "profile_picture", str(user_id), sha, result)

    if created and result.decision.verdict != Verdict.REJECT:
        direct, mirror = dhash_with_mirror(image)
        PhotoFingerprint.objects.update_or_create(
            owner_id=user_id,
            subject_id=str(user_id),
            defaults={"dhash_hex": f"{direct:016x}", "mirror_hex": f"{mirror:016x}"},
        )
    return case


def moderate_bio(user_id: int, text: str) -> ModerationCase:
    sha = hashlib.sha256(text.encode("utf-8")).hexdigest()
    existing = ModerationCase.objects.filter(subject_kind="bio", subject_id=str(user_id), content_sha256=sha).first()
    if existing:
        return existing
    result = run(
        TextSubject(user_id, text), remote_text_analyzers(),
        required_signals={m.TOXICITY, m.SCAM_HINT, m.CONTACT_INFO},
    )
    return _store(user_id, "bio", str(user_id), sha, result)[0]
