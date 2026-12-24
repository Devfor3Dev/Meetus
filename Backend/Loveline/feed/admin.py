from django.contrib import admin

from .models import Block, Impression, Match, Preference, ProfileStats, Report


@admin.register(Report)
class ReportAdmin(admin.ModelAdmin):
    list_display = ("id", "reporter", "reported", "reason", "status", "created_at")
    list_filter = ("reason", "status")
    actions = ["mark_reviewed"]

    @admin.action(description="Marquer comme traité")
    def mark_reviewed(self, request, queryset):
        queryset.update(status=Report.Status.REVIEWED)


@admin.register(Impression)
class ImpressionAdmin(admin.ModelAdmin):
    list_display = ("id", "viewer", "shown", "policy", "decision", "shown_at")
    list_filter = ("policy", "decision")
    readonly_fields = [f.name for f in Impression._meta.fields]


admin.site.register(Preference)
admin.site.register(ProfileStats)
admin.site.register(Match)
admin.site.register(Block)
