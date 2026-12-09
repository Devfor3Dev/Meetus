from django.contrib import admin, messages
from django.utils import timezone

from .models import FaceTemplate, ModelVersion, ModerationCase, PhotoFingerprint, ProfileVector, TasteVector


@admin.register(ModerationCase)
class ModerationCaseAdmin(admin.ModelAdmin):
    """Dossiers de modération en attente d'une décision humaine."""

    list_display = ("id", "owner", "subject_kind", "verdict", "human_verdict", "created_at")
    list_filter = ("verdict", "human_verdict", "subject_kind")
    search_fields = ("owner__email",)
    readonly_fields = ("owner", "subject_kind", "subject_id", "content_sha256", "verdict", "reasons", "signals", "created_at")
    actions = ["accept_selected", "reject_selected"]

    def _decide(self, request, queryset, verdict):
        updated = queryset.update(human_verdict=verdict, reviewed_by=request.user, reviewed_at=timezone.now())
        self.message_user(request, f"{updated} dossier(s) mis à jour.", messages.SUCCESS)

    @admin.action(description="Valider (décision humaine)")
    def accept_selected(self, request, queryset):
        self._decide(request, queryset, ModerationCase.Verdict.ACCEPT)

    @admin.action(description="Rejeter (décision humaine)")
    def reject_selected(self, request, queryset):
        self._decide(request, queryset, ModerationCase.Verdict.REJECT)


admin.site.register(PhotoFingerprint)
admin.site.register(ProfileVector)
admin.site.register(FaceTemplate)


@admin.register(ModelVersion)
class ModelVersionAdmin(admin.ModelAdmin):
    list_display = ("name", "version", "status", "n_train", "n_valid", "created_at", "activated_at")
    list_filter = ("name", "status")
    readonly_fields = ("weights", "metrics", "dataset_sha256", "n_train", "n_valid", "created_at", "activated_at")


admin.site.register(TasteVector)
