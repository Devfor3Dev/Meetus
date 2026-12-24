import uuid

from django.conf import settings
from django.contrib.auth.models import AbstractUser
from django.core.exceptions import ValidationError
from django.db import models

MAX_SIZE = 5 * 1024 * 1024  # 5 Mo


def validate_image(file):
    # 1. taille maximale
    if file.size > MAX_SIZE:
        raise ValidationError("Image trop lourde (5 Mo maximum).")
    # 2. on lit les premiers octets : le vrai type, pas le nom
    header = file.read(12)
    file.seek(0)
    is_png = header.startswith(b"\x89PNG")
    is_jpg = header.startswith(b"\xff\xd8")
    is_webp = header[:4] == b"RIFF" and header[8:12] == b"WEBP"
    if not (is_png or is_jpg or is_webp):
        raise ValidationError("Le fichier n'est pas une vraie image (PNG, JPG ou WEBP).")


def profile_upload_path(instance, filename):
    # nom aléatoire : on ne garde jamais le nom envoyé par l'utilisateur
    ext = filename.rsplit(".", 1)[-1].lower()
    return f"profile_pics/{uuid.uuid4().hex}.{ext}"


# Liste des filières (choix fermé, remplie dans l'admin)
class Filiere(models.Model):
    name = models.CharField(max_length=150, unique=True)
    # Identifiant stable échangé avec l'application (ex. "fast-physique"). Voir `manage.py seed_catalog`.
    slug = models.SlugField(max_length=64, unique=True, null=True, blank=True)

    def __str__(self):
        return self.name


# Liste des centres d'intérêt (choix fermé, remplie dans l'admin ou par fixture)
class Interest(models.Model):
    name = models.CharField(max_length=100, unique=True)
    # Identifiant stable échangé avec l'application (ex. "foot-barca").
    slug = models.SlugField(max_length=64, unique=True, null=True, blank=True)

    def __str__(self):
        return self.name


class CustomUser(AbstractUser):
    class Gender(models.TextChoices):
        MALE = "M", "Garçon"
        FEMALE = "F", "Fille"

    # À ADAPTER : garde les valeurs exactes de ton ami si elles diffèrent
    class Status(models.TextChoices):
        MEDIUM = "medium", "Medium"
        PREMIUM = "premium", "Premium"
        GOLD = "gold", "Gold"

    email = models.EmailField(unique=True)
    birth_day = models.DateField(blank=True, null=True)
    gender = models.CharField(max_length=1, choices=Gender.choices, blank=True)
    bio = models.TextField(max_length=500, blank=True)
    profile_picture = models.ImageField(
        upload_to=profile_upload_path,
        validators=[validate_image],
        blank=True,
        null=True,
    )
    filiere = models.ForeignKey(
        Filiere,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="utilisateurs",
    )
    interests = models.ManyToManyField(Interest, blank=True, related_name="users")
    status = models.CharField(
        max_length=10, choices=Status.choices, default=Status.MEDIUM
    )

    # L'application envoie l'âge (jamais la date) et le tient à jour : voir AgeSyncService côté Flutter.
    age = models.PositiveSmallIntegerField(null=True, blank=True)

    class Verification(models.TextChoices):
        NONE = "none", "Aucun document"
        PENDING = "pending", "En cours de vérification"
        APPROVED = "approved", "Vérifié"
        REJECTED = "rejected", "Refusé"
        DEFERRED = "deferred", "Reportée"

    verification_status = models.CharField(max_length=10, choices=Verification.choices, default=Verification.NONE)
    # Si la vérification est reportée : date limite avant bannissement et suppression (7 jours).
    verification_deadline = models.DateTimeField(null=True, blank=True)
    # True quand le parcours de création du profil est terminé : seuls ces profils entrent dans le swipe.
    profile_complete = models.BooleanField(default=False)
    # Équipe qui développe l'application : badge dédié. Distinct de `is_staff` (accès à l'admin).
    is_team_member = models.BooleanField(default=False)

    USERNAME_FIELD = "email"        # on se connecte avec l'email
    REQUIRED_FIELDS = ["username"]  # createsuperuser demande aussi un username

    def __str__(self):
        return self.email


def media_upload_path(instance, filename):
    # nom aléatoire : on ne garde jamais le nom envoyé par l'utilisateur
    ext = filename.rsplit(".", 1)[-1].lower()
    return f"profile_media/{instance.user_id}/{uuid.uuid4().hex}.{ext}"


class ProfileMedia(models.Model):
    """Vidéo ou photo du profil. Ce qu'on diffuse aux autres est `stream` (vidéo légère) ou `display`
    (photo réduite, sans EXIF), jamais `original`. Voir media_pipeline.py."""

    class Kind(models.TextChoices):
        VIDEO = "video", "Vidéo"
        PHOTO = "photo", "Photo"

    class Status(models.TextChoices):
        PENDING = "pending", "En attente"
        PROCESSING = "processing", "En traitement"
        READY = "ready", "Prêt"
        FAILED = "failed", "Échec"

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="media")
    kind = models.CharField(max_length=5, choices=Kind.choices)
    position = models.PositiveSmallIntegerField(default=0)
    original = models.FileField(upload_to=media_upload_path)
    stream = models.FileField(upload_to=media_upload_path, null=True, blank=True)
    thumbnail = models.ImageField(upload_to=media_upload_path, null=True, blank=True)
    duration_ms = models.PositiveIntegerField(null=True, blank=True)
    size_bytes = models.PositiveIntegerField(default=0)
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.PENDING)
    failure_code = models.CharField(max_length=32, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["kind", "position", "id"]
        constraints = [
            models.UniqueConstraint(fields=["user", "kind", "position"], name="uniq_media_slot"),
        ]
        indexes = [models.Index(fields=["user", "status"], name="media_user_status_idx")]

    def __str__(self):
        return f"{self.user_id} {self.kind} #{self.position} ({self.status})"
