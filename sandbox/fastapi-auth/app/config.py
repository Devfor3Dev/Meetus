"""Configuration de l'API d'essai, lue dans l'environnement ou dans un fichier .env."""

from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: str = "sqlite:///./dev.db"

    # Clé de signature des jetons d'accès. Obligatoire :
    jwt_secret: str

    # Adresse publique de l'API, utilisée pour fabriquer le lien « Ouvrir Loveline » de
    # l'e-mail du code. Depuis un téléphone, c'est l'adresse de votre machine ou d'un tunnel
    # (ngrok), pas localhost : à régler dans .env.
    public_base_url: str = " "

    # Identifiant client OAuth de type Web (Google Cloud), celui que le téléphone reçoit
    # comme serverClientId.
    google_client_id: str = ""

    # Application Facebook : l'identifiant et la clé secrète servent à vérifier les jetons.
    facebook_app_id: str = ""
    facebook_app_secret: str = ""

    access_token_ttl_seconds: int = 15 * 60
    refresh_token_ttl_seconds: int = 30 * 24 * 3600

    # Code à usage unique reçu par e-mail (inscription et connexion).
    otp_ttl_seconds: int = 10 * 60
    otp_max_attempts: int = 5
    resend_cooldown_seconds: int = 60

    # Dossier où l'API d'essai range les médias et les documents envoyés. En production,
    # ce sera un stockage objet, pas le disque du serveur.
    media_dir: str = "./media"

    # Appels voix et vidéo : serveur LiveKit (`docker compose up livekit` en local, clés de dev).
    livekit_url: str = "ws://10.0.2.2:7880"
    livekit_api_key: str = "devkey"
    livekit_api_secret: str = "secret-livekit-de-dev-0123456789abcdef"  # noqa: S105

    # Push : projet Firebase et fichier de compte de service. Vide : les push restent dans les logs.
    fcm_project_id: str = ""
    fcm_credentials_file: str = ""

    max_failed_logins: int = 5
    login_lock_seconds: int = 10 * 60

    # Mettre false uniquement en développement, où l'émulateur parle en http.
    cookie_secure: bool = True

    # Domaines autorisés pour l'inscription, séparés par des virgules. Vide signifie tous.
    allowed_email_domains: str = ""

    @property
    def email_domains(self) -> list[str]:
        return [d.strip().lower() for d in self.allowed_email_domains.split(",") if d.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()  # type: ignore[call-arg]
