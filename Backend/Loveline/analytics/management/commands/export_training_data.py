import json

from django.core.management.base import BaseCommand

from analytics import datasets, selectors


class Command(BaseCommand):
    help = "Exporte les données d'entraînement (en Parquet ou CSV compressé) avec un fichier de métadonnées (hash, dates, nombre de lignes)."

    def add_arguments(self, parser):
        parser.add_argument("output", help="chemin de sortie, sans extension")

    def handle(self, *args, output, **options):
        rows, dropped = datasets.clean(selectors.training_rows())
        frame = datasets.to_frame(rows)
        path = datasets.write(frame, output)
        info = datasets.manifest(frame, dropped=dropped)

        with open(output + ".manifest.json", "w", encoding="utf-8") as fh:
            json.dump(info, fh, indent=2, ensure_ascii=False)
        self.stdout.write(f"{info['rows']} lignes -> {path} (sha256 {info['sha256'][:12]}…)")
