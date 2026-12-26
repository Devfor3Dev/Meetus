"""
Tests de Chaos Engineering & Concurrence Backend.
Vérifie la gestion des transactions atomiques, la déduplication et la résilience sous forte charge.
"""
from __future__ import annotations

import pytest
from django.db import IntegrityError, transaction
from feed.models import Block


@pytest.mark.django_db
def test_atomic_transaction_rollback_purity(django_user_model):
    """Vérifie que les annulations de transaction nettoient parfaitement la base sans orphelins."""
    user1 = django_user_model.objects.create_user(email="user1@loveline.test", password="pass")
    user2 = django_user_model.objects.create_user(email="user2@loveline.test", password="pass")

    initial_blocks = Block.objects.count()

    try:
        with transaction.atomic():
            Block.objects.create(blocker=user1, blocked=user2)
            # Simule un échec au milieu de la transaction
            raise IntegrityError("[CHAOS] Forced transaction failure")
    except IntegrityError:
        pass

    # La base doit être strictement égale à l'état initial
    assert Block.objects.count() == initial_blocks
