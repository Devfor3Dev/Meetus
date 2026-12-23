from django.conf import settings
from django.db import models
from django.utils import timezone


class Event(models.Model):
    """
    Logs d'events en append-only : si on doit corriger un truc, on ajoute une nouvelle ligne.

    Ça vient de deux endroits.
    Pour `server`, c'est le back qui écrit direct quand il y a un feed ou un swipe, donc les timestamps sont fiables.
    Pour `app`, c'est le téléphone qui envoie ses signaux par batch (lecture vidéo, pause, temps d'attention).
    Comme le tel peut rester hors ligne des heures, `occurred_at` garde l'heure du tel (recalée si besoin) et `received_at` l'heure où on le reçoit.
    On surveille l'écart entre les deux dans nos checks de qualité.
    """


    event_id = models.UUIDField(unique=True) # ID généré par l'app : si elle renvoie le même batch deux fois, ça évite de créer des doublons.

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")

    type = models.CharField(max_length=24)

    source = models.CharField(max_length=6, default="app")

    occurred_at = models.DateTimeField()

    received_at = models.DateTimeField(default=timezone.now)

    request_id = models.UUIDField(null=True, blank=True)

    subject = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True, blank=True, related_name="+")

    payload = models.JSONField(default=dict)

    schema_version = models.PositiveSmallIntegerField(default=1)

    class Meta:
        indexes = [
            models.Index(fields=["type", "occurred_at"], name="evt_type_time_idx"),
            models.Index(fields=["user", "occurred_at"], name="evt_user_time_idx"),
            models.Index(fields=["request_id"], name="evt_request_idx"),
            models.Index(fields=["received_at"], name="evt_received_idx"),
        ]


class ProfileDailyStats(models.Model):
    """
    Stats agrégées par profil et par jour d'affichage.
    On recalcule tout à zéro chaque nuit sur les derniers jours (vu qu'un swipe ou une action peut tomber le lendemain),
    et relancer le script donne toujours le même résultat.
    """


    shown = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    day = models.DateField()
    impressions = models.PositiveIntegerField(default=0)

    likes = models.PositiveIntegerField(default=0)
    passes = models.PositiveIntegerField(default=0)
    video_plays = models.PositiveIntegerField(default=0)

    video_completes = models.PositiveIntegerField(default=0)
    dwell_ms_total = models.PositiveBigIntegerField(default=0)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["shown", "day"], name="uniq_daily_stats")]
        indexes = [models.Index(fields=["day"], name="daily_day_idx")]


class PipelineRun(models.Model):
    """
    Logs d'un run du pipeline : étapes passées, temps pris, erreurs et problèmes dans les données.
    """

    name = models.CharField(max_length=24)
    started_at = models.DateTimeField(default=timezone.now)
    finished_at = models.DateTimeField(null=True, blank=True)

    status = models.CharField(max_length=8, default="running")  # Statuts possibles : running, ok, partial ou failed.

    stages = models.JSONField(default=list)
    issues = models.JSONField(default=list)

    class Meta:
        ordering = ["-started_at"]


class MetricSnapshot(models.Model):
    """
    Une métrique produit pour une journée donnée (ex. taux de like, équité d'exposition).
    """

    day = models.DateField()
    name = models.CharField(max_length=40)
    value = models.FloatField()
    details = models.JSONField(default=dict)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["day", "name"], name="uniq_metric_day")]
        ordering = ["-day", "name"]
