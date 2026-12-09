from __future__ import annotations

import numpy as np
from django.conf import settings
from django.db import models

from . import vectors


class ModerationCase(models.Model):
    """Dossier de modération pour une version précise d'un contenu.

    La contrainte d'unicité sur le hash évite de créer un second dossier si la même tâche Celery est relancée.
    """

    class Subject(models.TextChoices):
        PROFILE_PICTURE = "profile_picture"
        PHOTO = "photo"
        VIDEO = "video"
        BIO = "bio"

    class Verdict(models.TextChoices):
        ACCEPT = "accept"
        REQUEST_CHANGE = "request_change"
        REVIEW = "review"
        REJECT = "reject"

    owner = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="moderation_cases")
    subject_kind = models.CharField(max_length=20, choices=Subject.choices)
    subject_id = models.CharField(max_length=64)
    content_sha256 = models.CharField(max_length=64)
    verdict = models.CharField(max_length=16, choices=Verdict.choices)
    reasons = models.JSONField(default=list)
    signals = models.JSONField(default=dict)
    model_versions = models.JSONField(default=dict)
    created_at = models.DateTimeField(auto_now_add=True)

    # Décision humaine : elle prime sur celle du modèle et sert plus tard à réentraîner.
    human_verdict = models.CharField(max_length=16, choices=Verdict.choices, blank=True)
    reviewed_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True, blank=True, related_name="+"
    )
    reviewed_at = models.DateTimeField(null=True, blank=True)
    appeal_note = models.TextField(blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["subject_kind", "subject_id", "content_sha256"], name="uniq_moderation_per_content"
            )
        ]
        indexes = [models.Index(fields=["verdict", "created_at"], name="mod_queue_idx")]

    @property
    def effective_verdict(self) -> str:
        return self.human_verdict or self.verdict


class PhotoFingerprint(models.Model):
    """Empreinte dHash (hex, 16 caractères) d'une photo, avec sa variante miroir."""

    owner = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="photo_fingerprints")
    subject_id = models.CharField(max_length=64)
    dhash_hex = models.CharField(max_length=16, db_index=True)
    mirror_hex = models.CharField(max_length=16)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["owner", "subject_id"], name="uniq_fingerprint_per_photo")]


class FaceTemplate(models.Model):
    """Vecteur biométrique conservé pour la vérification d'identité; la photo n'est pas stockée.

    Le vecteur est supprimé avec le compte et doit être purgé une fois la vérification terminée.
    """

    owner = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="face_templates")
    embedding = models.BinaryField()
    dim = models.PositiveSmallIntegerField()
    model_version = models.CharField(max_length=64)
    created_at = models.DateTimeField(auto_now_add=True)


class ProfileVector(models.Model):
    """Vecteur calculé à partir de la bio et des centres d'intérêt.

    Il est stocké en float32; si le volume impose une recherche côté SQL, on pourra passer à pgvector.
    """

    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="profile_vector")
    vector = models.BinaryField()
    dim = models.PositiveSmallIntegerField()
    model_version = models.CharField(max_length=64)
    updated_at = models.DateTimeField(auto_now=True)

    def as_array(self) -> np.ndarray:
        return vectors.from_bytes(bytes(self.vector), self.dim)


class TasteVector(models.Model):
    """Vecteur de goût calculé à partir des derniers swipes (voir `vectors.taste_vector`).

    `services.refresh_taste_vector` le recalcule après les swipes, pas pendant la construction du feed.
    """

    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="taste_vector")
    vector = models.BinaryField()
    dim = models.PositiveSmallIntegerField()
    swipes_used = models.PositiveIntegerField(default=0)
    updated_at = models.DateTimeField(auto_now=True)

    def as_array(self) -> np.ndarray:
        return vectors.from_bytes(bytes(self.vector), self.dim)


class ModelVersion(models.Model):
    """Registre des modèles appris; une seule version peut être active par nom.

    Un candidat remplace le modèle actif s'il fait mieux sur les mêmes swipes de validation
    (voir `training.should_promote`). Sinon, il reste enregistré avec ses métriques.
    """

    class Status(models.TextChoices):
        CANDIDATE = "candidate", "Candidat"
        ACTIVE = "active", "Actif"
        RETIRED = "retired", "Retiré"
        REJECTED = "rejected", "Rejeté"

    name = models.CharField(max_length=32)
    version = models.CharField(max_length=32)
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.CANDIDATE)
    weights = models.JSONField()
    metrics = models.JSONField(default=dict)
    dataset_sha256 = models.CharField(max_length=64, blank=True)
    n_train = models.PositiveIntegerField(default=0)
    n_valid = models.PositiveIntegerField(default=0)
    note = models.CharField(max_length=200, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    activated_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["name", "version"], name="uniq_model_version"),
            models.UniqueConstraint(
                fields=["name"], condition=models.Q(status="active"), name="one_active_model_per_name"
            ),
        ]
        ordering = ["-created_at"]

    def __str__(self) -> str:
        return f"{self.name} {self.version} ({self.status})"
