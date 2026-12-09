import json
from pathlib import Path

from django.core.management.base import BaseCommand
from django.db import transaction

from users.models import Filiere, Interest

CATALOG = Path(__file__).resolve().parents[2] / "catalog.json"


class Command(BaseCommand):
    help = (
        "Charge les filières et les centres d'intérêt avec leurs identifiants stables (slug), ceux que l'application envoie. "
        "Généré depuis lib/features/profile_setup/domain/ de l'application Flutter. Relancer ne duplique rien."
    )

    @transaction.atomic
    def handle(self, *args, **options):
        data = json.loads(CATALOG.read_text(encoding="utf-8"))
        created = updated = 0
        for model, items in ((Filiere, data["filieres"]), (Interest, data["interests"])):
            for item in items:
                # On retrouve d'abord par slug, puis par nom pour rattacher un slug à une ligne qui existait déjà.
                obj = model.objects.filter(slug=item["slug"]).first() or model.objects.filter(name=item["name"]).first()
                if obj is None:
                    model.objects.create(slug=item["slug"], name=item["name"])
                    created += 1
                elif obj.slug != item["slug"] or obj.name != item["name"]:
                    obj.slug, obj.name = item["slug"], item["name"]
                    obj.save(update_fields=["slug", "name"])
                    updated += 1
        self.stdout.write(f"catalogue : {created} créés, {updated} mis à jour")
