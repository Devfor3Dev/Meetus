"""Environnement Alembic : l'URL de la base vient de la même configuration que l'API."""

from logging.config import fileConfig

from alembic import context
from sqlalchemy import engine_from_config, pool

from app.auth import models as _auth_models  # noqa: F401
from app.config import get_settings
from app.database import Base
from app.feed import models as _feed_models  # noqa: F401
from app.profile import models as _profile_models  # noqa: F401
from app.users import models as _user_models  # noqa: F401

config = context.config
if config.config_file_name is not None:
    fileConfig(config.config_file_name)

target_metadata = Base.metadata
URL = get_settings().database_url


def run_migrations_offline() -> None:
    context.configure(url=URL, target_metadata=target_metadata, literal_binds=True)
    with context.begin_transaction():
        context.run_migrations()


def run_migrations_online() -> None:
    section = config.get_section(config.config_ini_section, {})
    section["sqlalchemy.url"] = URL
    connectable = engine_from_config(section, prefix="sqlalchemy.", poolclass=pool.NullPool)
    with connectable.connect() as connection:
        context.configure(connection=connection, target_metadata=target_metadata)
        with context.begin_transaction():
            context.run_migrations()


if context.is_offline_mode():
    run_migrations_offline()
else:
    run_migrations_online()
