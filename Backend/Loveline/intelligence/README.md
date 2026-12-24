# intelligence

Analyse des profils à l'inscription et classement du feed. Les fournisseurs de modération renvoient des signaux; les règles locales les convertissent en verdict.

Les modules restent à plat, comme dans une app Django. Les fonctions qui ne dépendent ni de Django ni du réseau se testent sans base de données.

| Module | Rôle |
| --- | --- |
| `models.py`, `admin.py` | Vecteurs de profil et de goût, modération, registre des modèles (`ModelVersion`) |
| `services.py`, `tasks.py` | Cas d'usage de la modération et tâches Celery |
| `selectors.py` | Lectures : poids actifs (avec cache), vecteur de repli |
| `taste.py` | Recalcul du vecteur de goût après un swipe |
| `training.py`, `training_service.py` | Apprentissage des poids, évaluation, règle champion / challenger |
| `ranking.py`, `rerank.py`, `bandit.py`, `vectors.py`, `eligibility.py`, `feed_assembly.py`, `metrics.py` | Classement : fonctions pures |
| `moderation.py`, `analyzers.py`, `pipeline.py`, `quality.py`, `phash.py`, `unionfind.py`, `video.py`, `media_io.py`, `contracts.py` | Modération : fonctions pures |
| `providers` | Clients des fournisseurs distants (Sightengine, Anthropic, embeddings) |

Le feed (profils affichés, swipes et journal des impressions) est géré par l'app `feed`. Le pipeline de données est dans `analytics`; voir `docs/data/pipeline-donnees.md`.

Pour lancer les tests depuis `..` : `python -m unittest discover -s intelligence/tests -t .`.

Conception : `docs/ml/01-architecture-ml.md`. Fournisseurs et données : `docs/ml/03-fournisseurs-et-donnees.md`.
Intégration : `docs/ml/02-demandes-equipe-django.md`, en partie dépassé par `docs/data/pipeline-donnees.md`.
