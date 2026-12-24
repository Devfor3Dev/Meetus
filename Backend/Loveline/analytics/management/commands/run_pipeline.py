from django.core.management.base import BaseCommand, CommandError

from analytics import services, stages


class Command(BaseCommand):
    help = "Lance le pipeline de données (toutes les nuits ou chaque semaine). Mettez en cron si vous n'utilisez pas Celery."

    def add_arguments(self, parser):
        parser.add_argument("name", choices=sorted(stages.PIPELINES))

    def handle(self, *args, name, **options):
        run = services.run_pipeline(name)

        for stage in run.stages:
            line = f"{stage['name']:<20} {stage['status']:<8} {stage['seconds']:>7.2f}s  {stage['details'] or stage['error']}"
            self.stdout.write(line)

        for issue in run.issues:
            self.stderr.write(f"[{issue['severity']}] {issue['check']} x{issue['count']} : {issue['detail']}")

# On renvoie un code d'erreur (non nul) pour que le cron ou le monitoring sache tout de suite si le job de la nuit a planté.

        if run.status != "ok" or any(i["severity"] == "error" for i in run.issues):
            raise CommandError(f"pipeline {name} : {run.status}")
