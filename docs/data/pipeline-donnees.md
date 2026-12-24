# Fil de swipe et pipeline de données

Ce document décrit la couche Django du swipe (apps `feed`, `analytics`, `intelligence`, et les ajouts à `users`), le journal
qui alimente le futur apprentissage, le pipeline qui le traite, et ce qui n'est **pas** encore vérifié.

## Vue d'ensemble

```
 Application ──GET /feed/──────────► feed.services.build_feed
      │                                 │ 1. exclut : bloqués, déjà décidés, en cours d'affichage
      │                                 │ 2. filtre : genre voulu, âge, filières, médias prêts, préférences réciproques
      │                                 │ 3. classe (intelligence.ranking) + places tirées au hasard (feed.policy)
      │                                 ▼
      │                           Impression  ← score, mesures figées, politique, probabilité d'affichage
      │
      ├──POST /feed/swipes/──► Like (état) + Impression.decision + Match + ProfileStats + Event(swipe)
      │
      └──POST /events/ (par paquets, hors ligne possible) ──► Event (vidéo lue, pause, durée d'attention…)

 Chaque nuit  : réconciliation des compteurs → agrégats → contrôles qualité → métriques → purge
 Chaque semaine : contrôles qualité → entraînement → promotion seulement si le modèle bat l'actuel
```

## Pourquoi la table `Impression` est centrale

Pour apprendre qui plaît à qui, il faut savoir **ce qui a été montré, avec quelles mesures, et ce que la personne a décidé**.
Trois règles évitent les erreurs classiques :

1. **Les mesures sont figées à l'affichage** (`Impression.features`). Les recalculer plus tard avec les vecteurs du jour ferait
   entrer le futur dans l'entraînement : le vecteur de goût d'aujourd'hui contient déjà le swipe qu'on veut prédire. Cela
   décalerait aussi l'entraînement de ce que le serveur calcule en direct.
2. **Une part des places est tirée au hasard** (`FEED_EXPLORE_RATE`, 5 % par défaut). Un modèle entraîné seulement sur ce
   que le classement a choisi de montrer ne peut pas découvrir qu'il se trompe. Sur ces places, la probabilité d'affichage est
   connue exactement (`explore_rate / n_candidats`), ce qui permet plus tard d'évaluer un nouveau modèle sur des données
   passées sans le déployer (bibliothèque `obp`).
3. **La décision est séparée de l'état.** `likes.Like` garde l'état courant d'une paire (un seul like ou dislike). `Impression`
   garde l'historique : un profil passé peut revenir, et chaque apparition est une ligne.

## Deuxièmes chances et médias

- Un profil **liké** n'est jamais reproposé. Un profil **passé** peut revenir après 30 jours, puis 60, puis 120, quatre
  apparitions au plus (`FEED_RESURFACE_DAYS`, `FEED_MAX_APPEARANCES`).
- Les médias d'un profil sont ordonnés vidéos d'abord. À chaque nouvelle apparition, c'est le média suivant de la liste
  `vidéos + photos` qui ouvre : avec une seule vidéo, la 2e apparition s'ouvre sur la première photo, la 3e sur la deuxième.
- Un compte n'entre dans les fils qu'avec `profile_complete`, une `age`, et au moins un média au statut `ready`.

## Retour, Super like et Boost

Trois fonctions de swipe, toutes côté serveur : l'application ne décide jamais d'un droit, elle affiche ce que le serveur lui dit.

- **Super like** : un like qui place la personne **en tête du fil** de celle qui le reçoit (politique `priority`, deux places au plus,
  `FEED_PRIORITY_SLOTS`), avec `super_liked_you: true` pour que l'application l'indique. Un seul par paire. Il est accepté par le serveur
  **avant** que la carte parte (le quota se vérifie dans une transaction verrouillée) : jamais mis en file hors ligne.
- **Retour** : annule le dernier swipe s'il date de moins de 10 minutes (`FEED_REWIND_WINDOW_SECONDS`). L'état de la paire revient à ce qu'il
  était avant (un pass d'une apparition précédente est rétabli), les compteurs du profil sont corrigés, un super like annulé est rendu. Un
  like qui a donné un match ne s'annule pas : l'autre personne a déjà été prévenue.
- **Boost** : pendant `FEED_BOOST_MINUTES` (30), le score du profil est multiplié par `BOOST_MULTIPLIER` (3) dans les fils des autres. Un seul à la
  fois. Les impressions boostées et prioritaires sont **exclues de l'entraînement** : elles ne reflètent pas le classement ordinaire.

**Droits par abonnement** (`settings.FEED_ENTITLEMENTS`, valeurs de départ À VALIDER avec le produit ; `None` = illimité, `0` = réservé aux autres) :

| Abonnement | Retours par jour | Super likes par jour | Boosts par mois |
| --- | --- | --- | --- |
| `medium` (gratuit) | 0 | 1 | 0 |
| `premium` | illimité | 5 | 1 |
| `gold` | illimité | 10 | 3 |

L'abonnement en cours est le dernier `Subscription` non expiré, à défaut le gratuit. Le badge affiché à côté du nom, lui, lit `CustomUser.status` :
les deux doivent rester cohérents.

## Médias : ce qui est diffusé n'est jamais l'original

`users/media_pipeline.py`, testé ici avec un vrai `ffmpeg` : une vidéo de 14,4 Mo (720×1280, 19 s) devient 1,1 Mo
(480×854, H.264 et AAC, index en tête de fichier pour démarrer la lecture avant la fin du téléchargement). Une vignette JPEG
est produite. Les photos sont réduites et **leurs métadonnées EXIF sont supprimées** (position GPS, modèle du téléphone).
`ffmpeg` doit être installé sur le serveur (le `Dockerfile` l'ajoute). Un média refusé passe en `failed` avec un code stable
(`video_too_long`, `unreadable_media`…) au lieu de relancer indéfiniment une tâche qui échouera toujours.

## Contrat d'API pour l'application

Tout demande l'utilisateur connecté. Erreurs : `{"error": {"code", "message"}}`.

| Appel | Entrée | Réponse |
| --- | --- | --- |
| `GET /feed/?size=10` | `size` de 1 à 20 | `{"request_id", "items": [{"impression_id", "profile": {...}}]}`. À appeler quand il reste 3 profils à montrer |
| `POST /feed/swipes/` | `{"impression_id", "decision": "like", "pass" ou "super_like", "dwell_ms"?}` | `{"matched", "match_id"}`. Rejouable : même décision = même réponse ; autre décision = 409 `already_decided`. Un super like peut être refusé : 403 `entitlement_required` |
| `POST /feed/rewind/` | aucune | `{"item": {...}}` : le profil du dernier swipe, tel qu'il était affiché. 409 `nothing_to_rewind` (rien de récent), 409 `cannot_rewind_match`, 403 `entitlement_required` |
| `POST /feed/boost/` | aucune | 201 `{"active_until"}`. 409 `boost_active`, 403 `entitlement_required` |
| `GET /feed/entitlements/` | aucune | `{"plan", "rewind": {...}, "super_likes": {"limit", "remaining"}, "boost": {"limit", "remaining", "minutes", "active_until"}}` |
| `GET` ou `PUT /feed/preferences/` | `age_min`, `age_max`, `only_verified`, `filieres` (identifiants) | l'état courant |
| `POST /feed/block/`, `POST /feed/report/` | `{"user_id"}` ; `{"user_id", "reason", "details"?}` | 200 ; 201 |
| `POST /events/` | `{"events": [...]}`, 100 au plus | `{"accepted", "duplicates", "rejected": [{"index", "code"}]}` |

`profile` contient `id`, `first_name`, `age`, `bio`, `filiere` (`id` et `name`), `interests`, `verified`, `badge`
(`kind` parmi `team`, `gold`, `premium`, `verified`, ou `null`, avec un `label` lisible) et `media` (`kind`, `url`, `thumbnail_url`,
`duration_ms`). Le badge est décidé par le serveur : personne ne peut se l'attribuer.

**Événements de l'application.** Types : `video_play`, `video_pause`, `video_complete`, `photo_view`, `profile_open`,
`session_start`, `session_end`. Chacun porte `event_id` (UUID **généré par l'application**), `type`, `occurred_at` (ISO 8601 avec
fuseau), et au besoin `request_id`, `subject_id` et un `payload` limité à des champs connus (`media_id`, `position_ms`,
`watched_ms`, `dwell_ms`, `duration_ms`). Les types `swipe` et `feed_request` sont écrits par le serveur seul. L'application doit
**garder une file locale** et renvoyer un paquet tant qu'elle n'a pas reçu de réponse : l'identifiant d'événement rend le renvoi
sans danger. Un événement de plus de 7 jours est refusé, une horloge en avance est ramenée à l'heure du serveur.

## Pipeline

`python manage.py run_pipeline nightly` ou `weekly` (à planifier avec cron), ou Celery beat (`ASYNC_JOBS=True`, planning déjà
dans `settings.py`). Chaque étape est isolée : une panne du rollup n'empêche pas la purge. La trace est dans `PipelineRun`
(étapes, durées, erreurs, anomalies) et la commande sort avec un code non nul si quelque chose a échoué.

| Étape | Rôle |
| --- | --- |
| `reconcile_counters` | Recompte vues et likes depuis le journal et corrige `ProfileStats`. Les compteurs sont une optimisation : le journal a raison |
| `daily_rollup` | `ProfileDailyStats` sur les 3 derniers jours (une décision peut arriver le lendemain). Idempotent |
| `quality_checks` | Voir ci-dessous. Gravité `error` : l'entraînement est suspendu |
| `metrics_snapshot` | Gini de l'exposition, part des 10 % de profils les plus likés, taux de like, part de places au hasard, profils jamais montrés |
| `retention` | Supprime les événements bruts de plus de 180 jours. Agrégats et impressions sont gardés |
| `train_affinity` (hebdomadaire) | Voir ci-dessous |

**Contrôles de qualité.** Mesures absentes ou non finies, version des mesures différente de celle du code, probabilité
d'affichage hors de ]0, 1], place « hasard » sans probabilité, décision antérieure à l'affichage, identifiants d'événement dupliqués,
dérive des compteurs, écart d'horloge des téléphones trop grand, plus aucun événement reçu, taux de like proche de 0 % ou 100 %.

**Entraînement et promotion.** Découpe **chronologique** (on entraîne sur le passé, on valide sur ce qui suit). Le modèle appris et
le modèle en place sont évalués sur les **mêmes** swipes de validation, de préférence sur les places tirées au hasard (seules données non influencées par
le classement). Il est promu seulement si la validation est assez grande, si son AUC dépasse celle du hasard et du champion d'au
moins 0,005, et si la perte logarithmique ne se dégrade pas de plus de 0,002. Sinon il est gardé `rejected` avec ses métriques.
Chaque modèle garde l'empreinte SHA-256 de son jeu de données : `manage.py export_training_data <chemin>` exporte le même jeu
(Parquet ou CSV compressé) avec son manifeste.

## Mise en route

```bash
pip install -r requirements.txt          # ffmpeg doit aussi être installé sur la machine
python manage.py makemigrations users feed analytics intelligence
python manage.py migrate
python manage.py seed_catalog            # filières et centres d'intérêt, avec leurs identifiants (slug)
python manage.py test feed analytics     # tests qui utilisent la base
```

Les migrations ne sont **pas** fournies : `makemigrations` les génère à partir des modèles, ce qui est plus sûr que de les écrire
à la main sans pouvoir lancer Django. Vérifie celle de `users` : elle ajoute des champs (`age`, `verification_status`, `profile_complete`,
`is_team_member`…), `slug` sur `Filiere` et `Interest`, et le modèle `ProfileMedia`.

## Ce qui n'est pas vérifié

- **Django n'était pas installé dans l'environnement où j'ai écrit ce code.** Les modèles, services, vues et tests qui utilisent la
  base (`test_db_*.py`) n'ont pas été exécutés. Ce qui l'a été : toute la logique pure (239 tests : politique du fil, validation des
  événements, agrégats, contrôles qualité, jeu d'entraînement, promotion, classement, modération, traitement vidéo avec un vrai
  `ffmpeg`, suppression des EXIF) et un trajet complet simulé du classement jusqu'au modèle appris. Un contrôle statique
  (syntaxe, noms non définis, imports internes) n'a rien relevé.
- **Aucune requête n'a tourné sur PostgreSQL.** `ORDER BY RANDOM()` et `bulk_create(ignore_conflicts=True)` sont des appels
  courants, mais à confirmer.
- **L'authentification n'est pas branchée.** Les vues lisent `request.user`. Il manque la couche Bearer qui correspond au
  contrat de l'API d'essai (`/auth/*`).
- **Le classement part de vecteurs de repli.** Tant que les bios n'ont pas d'embedding (`providers/embeddings.py` attend une vraie
  clé), les profils sont comparés par leurs centres d'intérêt (hachage stable). Cela fonctionne, mais c'est plus pauvre.
- **Pas de filtrage collaboratif.** Avec peu de swipes, il n'apporterait rien. Quand il y en aura, le point d'entrée est
  `ranking.score_candidate`.

## À décider

1. **Le badge** : un abonné premium ou gold **non vérifié** reçoit aujourd'hui le badge de son abonnement. Une coche se lit
   comme « identité vérifiée » : veux-tu la réserver aux profils vérifiés ? (une ligne à changer dans `users/badges.py`)
2. **Genre** : règle fixe, sans réglage. Un garçon ne voit que des filles et inversement (`feed/policy.py::opposite_gender`), appliquée par le serveur quoi que l'application envoie. Un compte sans genre renseigné ne voit personne et n'est vu de personne.
3. **`settings.py` ignore `DATABASE_URL`** (SQLite codée en dur) alors que `docker-compose.yml` fournit PostgreSQL. Et
   `requirements.txt` fixe Django 5.2 alors que les migrations existantes ont été générées par Django 6.1.
4. **Les likes en attente** ne déclenchent pas de notification : dans un swipe, voir qui t'a liké est souvent une offre payante.
