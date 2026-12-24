from django.conf import settings
from django.db import models
from django.utils import timezone


class Preference(models.Model):
    """Les filtres du swipe : tranche d'âge, profils vérifiés, filières, """

    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="feed_preference")
    age_min = models.PositiveSmallIntegerField(default=18)
    age_max = models.PositiveSmallIntegerField(default=99)
    only_verified = models.BooleanField(default=False)
    filieres = models.ManyToManyField("users.Filiere", blank=True, related_name="+")
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        constraints = [
            models.CheckConstraint(condition=models.Q(age_min__lte=models.F("age_max")), name="pref_age_order"),
            models.CheckConstraint(condition=models.Q(age_min__gte=18), name="pref_age_adult"),
        ]


class ProfileStats(models.Model):
    """Compteurs d'exposition d'un profil, mis à jour au fil de l'eau (F expressions, donc sans course).
    Le classement les lit pour freiner les profils très montrés et pousser les nouveaux. La source de vérité est
    le journal d'impressions : le pipeline de nuit recompte et corrige les dérives (analytics.stages)."""

    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, primary_key=True, related_name="feed_stats")
    views = models.PositiveIntegerField(default=0)
    likes_received = models.PositiveIntegerField(default=0)
    passes_received = models.PositiveIntegerField(default=0)
    matches = models.PositiveIntegerField(default=0)
    first_shown_at = models.DateTimeField(null=True, blank=True)
    updated_at = models.DateTimeField(auto_now=True)


class Impression(models.Model):
    """
    Un profil affiché à un utilisateur. On va dire que c'est la table centrale de notre pipeline de données.

    Tout ce dont on a besoin pour le train est enregistré pile au moment de l'affichage : le score, les features qui ont servi à le calculer,
    la stratégie qui a choisi ce profil et sa probabilité de sélection.
    Si vous essayez de recalculer tout ça plus tard avec les vecteurs du jour, ça va créer du data leakage dans le modèle.
    Après, on ajoute juste la décision (like ou pass) dès que la personne swipe.
    """

    class Policy(models.TextChoices):
        RANKED = "ranked", "Classé"
        EXPLORE = "explore", "Tiré au hasard"
        RESURFACE = "resurface", "Deuxième chance"
        PRIORITY = "priority", "Prioritaire (super like reçu)"

    request_id = models.UUIDField(db_index=True)
    viewer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    shown = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    media = models.ForeignKey("users.ProfileMedia", on_delete=models.SET_NULL, null=True, blank=True, related_name="+")
    position = models.PositiveSmallIntegerField()
    appearance = models.PositiveSmallIntegerField(default=0)  # 0 = première fois que ce profil est montré à cette personne
    policy = models.CharField(max_length=10, choices=Policy.choices)
    algo_version = models.CharField(max_length=40)
    score = models.FloatField(null=True, blank=True)

    # Probabilité d'affichage. Exacte seulement pour la politique « explore » ; null sinon.
    propensity = models.FloatField(null=True, blank=True)
    features = models.JSONField(default=dict)
    shown_at = models.DateTimeField(default=timezone.now)
    # "like", "super_like", "dislike" ou vide
    decision = models.CharField(max_length=10, blank=True)

# Le profil affiché avait un boost actif. On l'écarte de l'entraînement vu que ça ne correspond pas au classement normal.
    boosted = models.BooleanField(default=False)
    decided_at = models.DateTimeField(null=True, blank=True)
    dwell_ms = models.PositiveIntegerField(null=True, blank=True)

    class Meta:
        indexes = [
            models.Index(fields=["viewer", "-shown_at"], name="imp_viewer_idx"),
            models.Index(fields=["shown", "-shown_at"], name="imp_shown_idx"),
            models.Index(fields=["decided_at"], name="imp_decided_idx"),
            models.Index(fields=["viewer", "shown", "-shown_at"], name="imp_pair_idx"),
        ]
        constraints = [
            models.CheckConstraint(condition=~models.Q(viewer=models.F("shown")), name="imp_not_self"),
            models.CheckConstraint(
                condition=models.Q(decision__in=["", "like", "super_like", "dislike"]), name="imp_decision_values"
            ),
        ]


class Match(models.Model):
    """
    Deux likes réciproques. On ordonne toujours la paire (`user_a < user_b`) pour avoir qu'une seule ligne par match.
    """

    user_a = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    user_b = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["user_a", "user_b"], name="unique_match"),
            models.CheckConstraint(condition=models.Q(user_a__lt=models.F("user_b")), name="match_ordered"),
        ]


class Block(models.Model):
    blocker = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="blocks_made")
    blocked = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="blocks_received")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["blocker", "blocked"], name="unique_block"),
            models.CheckConstraint(condition=~models.Q(blocker=models.F("blocked")), name="no_self_block"),
        ]


class Report(models.Model):
    class Reason(models.TextChoices):
        FAKE = "fake", "Faux profil"
        INAPPROPRIATE = "inappropriate", "Contenu inapproprié"
        HARASSMENT = "harassment", "Harcèlement"
        MINOR = "minor", "Mineur"
        SCAM = "scam", "Arnaque"
        OTHER = "other", "Autre"

    class Status(models.TextChoices):
        OPEN = "open", "Ouvert"
        REVIEWED = "reviewed", "Traité"

    reporter = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="reports_made")
    reported = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="reports_received")
    reason = models.CharField(max_length=14, choices=Reason.choices)
    details = models.CharField(max_length=500, blank=True)
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.OPEN)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [models.CheckConstraint(condition=~models.Q(reporter=models.F("reported")), name="no_self_report")]


class SuperLike(models.Model):
    """
    Un super like envoyé. Ça sert à compter le quota du jour et à faire passer ce profil en priorité chez la personne qui le reçoit.
    C'est rattaché à l'affichage : si vous annulez (Retour), ça supprime la ligne et vous récupérez votre super like.
    """


    sender = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    receiver = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="super_likes_received")
    impression = models.OneToOneField(Impression, null=True, blank=True, on_delete=models.SET_NULL, related_name="super_like")
    created_at = models.DateTimeField(default=timezone.now)

    class Meta:
        indexes = [
            models.Index(fields=["sender", "-created_at"], name="superlike_sender_idx"),
            models.Index(fields=["receiver", "-created_at"], name="superlike_receiver_idx"),
        ]
        constraints = [
            models.UniqueConstraint(fields=["sender", "receiver"], name="one_super_like_per_pair"),
            models.CheckConstraint(condition=~models.Q(sender=models.F("receiver")), name="no_self_super_like"),
        ]


class Boost(models.Model):
    """Période pendant laquelle un profil est poussé dans les fils des autres."""

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="boosts")
    started_at = models.DateTimeField(default=timezone.now)
    ends_at = models.DateTimeField()

    class Meta:
        indexes = [models.Index(fields=["user", "-started_at"], name="boost_user_idx"), models.Index(fields=["ends_at"], name="boost_end_idx")]
        constraints = [models.CheckConstraint(condition=models.Q(ends_at__gt=models.F("started_at")), name="boost_positive_length")]
