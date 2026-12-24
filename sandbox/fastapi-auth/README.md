# Loveline — FastAPI Sandbox Authentication Server

[![Python](https://img.shields.io/badge/Python-3.11+-3776AB?style=for-the-badge&logo=python&logoColor=white)](https://python.org)
[![FastAPI](https://img.shields.io/badge/FastAPI-0.115+-009688?style=for-the-badge&logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com)
[![Docker](https://img.shields.io/badge/Docker-Supported-2496ED?style=for-the-badge&logo=docker&logoColor=white)](https://docker.com)
[![Pytest](https://img.shields.io/badge/Tests-Pytest_Passing-0A9EDC?style=for-the-badge&logo=pytest&logoColor=white)]()

Ce serveur d'essai léger basé sur **FastAPI** implémente l'intégralité du contrat d'authentification ([docs/contrat-api-auth.md](../../docs/contrat-api-auth.md)) pour l'application mobile Loveline. Il permet de développer, tester et simuler le flux d'authentification complet (Inscription, Connexion E-mail, Google OAuth, Facebook Login, Jetons JWT et Lien de confirmation) sans nécessiter de backend de production.

---

##  Table des matières

- [Fonctionnalités & Architecture](#-fonctionnalités--architecture)
- [Prérequis](#-prérequis)
- [Installation & Démarrage Rapide](#-installation--démarrage-rapide)
  - [Option A : Exécution Native (Python / Virtualenv)](#option-a--exécution-native-python--virtualenv)
  - [Option B : Exécution via Docker Compose](#option-b--exécution-via-docker-compose)
- [Configuration des Variables d'Environnement](#-configuration-des-variables-denvironnement)
- [Simulation de l'e-mail du code OTP](#-simulation-de-le-mail-du-code-otp)
- [Exposition Réseau & Tunnels (Ngrok)](#-exposition-réseau--tunnels-ngrok)
- [Documentation des Endpoints API](#-documentation-des-endpoints-api)
- [Tests Automatisés & Qualité](#-tests-automatisés--qualité)

---

## ️ Fonctionnalités & Architecture

- **Gestion des sessions JWT :** Émission de jetons d'accès éphémères (`Bearer Token`) et de jetons de rafraîchissement sécurisés (`HttpOnly Cookie`).
- **Rotation & Révocation :** Révocation automatique des sessions en cas de réutilisation frauduleuse de jetons.
- **Support Multi-fournisseurs :** Validation des jetons d'identité Google et Facebook avec vérification côté serveur.
- **Sécurité anti-brute-force :** Verrouillage automatique des comptes après 5 échecs consécutifs.
- **Fil de profils :** Cartes, médias, préférences, swipes, matchs, blocages, signalements et quotas de démonstration.
- **Base de données polyvalente :** Fonctionne nativement sur **SQLite** en développement local, ou **PostgreSQL** via Docker Compose.

---

##  Prérequis

- **Python :** `>= 3.11`
- **Pip** & **Virtualenv**
- **Docker** et **Docker Compose** *(optionnel, pour l'environnement conteneurisé)*

---

##  Installation & Démarrage Rapide

### Option A : Exécution Native (Python / Virtualenv)

1. **Créer et activer un environnement virtuel :**
   ```bash
   # Linux / macOS
   python3 -m venv .venv
   source .venv/bin/activate

   # Windows (PowerShell)
   python -m venv .venv
   .\.venv\Scripts\Activate.ps1
   ```

2. **Installer les dépendances de développement :**
   ```bash
   pip install -r requirements-dev.txt
   ```

3. **Configurer l'environnement :**
   ```bash
   cp .env.example .env
   ```
   *Éditez le fichier `.env` pour générer une valeur sécurisée pour `JWT_SECRET`.*

4. **Appliquer les migrations de la base de données (Alembic) :**
   ```bash
   alembic upgrade head
   ```

5. **Démarrer le serveur Uvicorn :**
   ```bash
   uvicorn app.main:app_factory --factory --host 0.0.0.0 --port 8000 --reload
   ```

---

### Option B : Exécution via Docker Compose

Pour démarrer une instance complète avec une base de données **PostgreSQL** dédiée :

```bash
docker compose up --build
```

L'API sera accessible sur `http://localhost:8000`.

---

##  Configuration des Variables d'Environnement

Le fichier `.env` accepte les paramètres suivants :

| Variable | Description | Valeur par défaut | Obligatoire |
| --- | --- | --- | --- |
| `JWT_SECRET` | Clé secrète de signature des jetons JWT | *Aucune* | **Oui** |
| `PUBLIC_BASE_URL` | URL publique du serveur, pour le bouton « Ouvrir Loveline » | `http://localhost:8000` | **Oui** |
| `MEDIA_DIR` | Dossier des médias et documents envoyés | `./media` | Non |
| `COOKIE_SECURE` | Exige HTTPS pour le cookie `refresh_token` (`false` en dev HTTP) | `false` | Non |
| `DATABASE_URL` | URL de connexion SQLAlchemy (SQLite / PostgreSQL) | `sqlite:///./sandbox.db` | Non |
| `GOOGLE_CLIENT_ID` | Client ID OAuth Web pour vérifier les jetons Google | *Vide* | Pour Google |
| `FACEBOOK_APP_ID` | Identifiant d'application Facebook | *Vide* | Pour Facebook |
| `FACEBOOK_APP_SECRET` | Clé secrète d'application Facebook | *Vide* | Pour Facebook |
| `ALLOWED_EMAIL_DOMAINS` | Domaines autorisés (ex: `univ.fr,student.fr`) | *Vide (Autorise tout)* | Non |

---

##  Simulation de l'e-mail du code OTP

En environnement Sandbox local, l'envoi d'e-mails réels est désactivé. Le serveur écrit le code dans la **console terminal** :

1. À l'inscription, ou à la connexion une fois le mot de passe accepté, le terminal affiche :
   ```text
   Code de vérification pour awa@exemple.tg (Awa) : 482913 | ouvrir l'app : http://localhost:8000/auth/otp/open
   ```
2. Copie le code, puis colle-le dans l'écran « Entre le code reçu par e-mail » de l'application.
3. Le lien `/auth/otp/open` imite le bouton « Ouvrir Loveline » de l'e-mail : ouvert sur le téléphone, il déclenche `loveline://otp` et ramène dans l'application.

Le code vaut dix minutes (`OTP_TTL_SECONDS`), cinq essais (`OTP_MAX_ATTEMPTS`), et un renvoi n'est possible qu'après 60 secondes (`RESEND_COOLDOWN_SECONDS`).

---

##  Exposition Réseau & Tunnels (Ngrok)

Pour permettre à un **téléphone physique** de contacter le serveur Sandbox local :

1. **Lancer Ngrok :**
   ```bash
   ngrok http 8000
   ```
2. **Reporter l'URL HTTPS générée dans votre fichier `.env` :**
   ```env
   PUBLIC_BASE_URL=https://a1b2-34-89-10.ngrok-free.app
   ```
3. **Redémarrer Uvicorn** pour prendre en compte l'adresse du serveur.

---

##  Documentation des Endpoints API

Toutes les réponses d'erreur suivent le format standardisé `{"error": {"code": "...", "message": "..."}}`.

| Endpoint | Méthode | Rôle |
| --- | --- | --- |
| `POST /auth/check-email` | `POST` | Vérifie l'existence et l'état de vérification d'un compte. |
| `POST /auth/register` | `POST` | Inscription initiale (envoie le code). |
| `POST /auth/otp/verify` | `POST` | Contrôle le code et ouvre la session (inscription et connexion). |
| `POST /auth/otp/resend` | `POST` | Renvoie un code (réponse toujours identique). |
| `GET /auth/otp/open` | `GET` | Page du bouton de l'e-mail, redirige vers `loveline://otp`. |
| `POST /auth/login` | `POST` | Mot de passe contrôlé, puis le code part (202). |
| `PATCH /me/profile` | `PATCH` | Genre, âge, filière, centres d'intérêt, bio. |
| `POST /me/profile/complete` | `POST` | Termine la création du profil (422 s'il manque quelque chose). |
| `POST /me/media`, `DELETE /me/media/{id}` | | Vidéos et photos (5 de chaque, 20 s et 20 Mo, 10 Mo). |
| `POST /me/verification`, `/me/verification/defer` | | Document d'identité, ou report de 7 jours. |
| `POST /auth/google` | `POST` | Connexion OAuth via Google ID Token. |
| `POST /auth/facebook` | `POST` | Connexion via Facebook Access Token. |
| `POST /auth/refresh` | `POST` | Renouvellement du jeton d'accès via le cookie `refresh_token`. |
| `POST /auth/logout` | `POST` | Révocation de la session en cours. |
| `GET /auth/me` | `GET` | Récupère le profil de l'utilisateur connecté. |
| `PATCH /auth/me` | `PATCH` | Met à jour le nom et prénom de l'utilisateur. |
| `GET /feed/` | `GET` | Renvoie des cartes pour les profils complets compatibles, avec leurs médias. |
| `GET /feed/preferences/` | `GET` | Lit les filtres d'âge, de vérification et de filière. |
| `PUT /feed/preferences/` | `PUT` | Modifie ces filtres. |
| `POST /feed/swipes/` | `POST` | Enregistre un like, un pass ou un super like et crée le match réciproque. |
| `POST /feed/rewind/`, `/feed/boost/` | `POST` | Annule un swipe récent ou active un boost. |
| `GET /feed/entitlements/` | `GET` | Renvoie les quotas du plan sandbox `medium`. |
| `POST /feed/block/`, `/feed/report/` | `POST` | Bloque ou signale un profil. |
| `GET /feed/media/{id}` | `GET` | Sert le média avec l'URL temporaire signée renvoyée dans la carte. |
| `POST /events/` | `POST` | Valide et stocke les événements envoyés par l'application. |

Le fil n'invente pas de profils : il ne renvoie que les comptes ayant terminé leur profil, ajouté au moins une photo ou vidéo, et correspondant aux critères des deux personnes. Si aucun autre compte ne remplit ces conditions, `items` est simplement vide. Les URLs de média sont absolues et signées pour une heure afin que le lecteur Flutter puisse charger photos et vidéos sans en-tête JWT. Lancez `alembic upgrade head` pour créer les tables nécessaires au feed.

---

##  Tests Automatisés & Qualité

La suite sandbox couvre l'authentification, les profils et le feed avec des tests d'intégration :

```bash
# Exécuter l'ensemble des tests Pytest
pytest

# Lancer l'analyse statique et le formateur Ruff
ruff check .
ruff format --check .

# Vérifier la cohérence des migrations Alembic
alembic check
```
