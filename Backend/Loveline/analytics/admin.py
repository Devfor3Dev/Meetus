from django.contrib import admin

from .models import Event, MetricSnapshot, PipelineRun, ProfileDailyStats


@admin.register(PipelineRun)
class PipelineRunAdmin(admin.ModelAdmin):
    list_display = ("name", "status", "started_at", "finished_at")
    list_filter = ("name", "status")
    readonly_fields = [f.name for f in PipelineRun._meta.fields]


@admin.register(MetricSnapshot)
class MetricSnapshotAdmin(admin.ModelAdmin):
    list_display = ("day", "name", "value")
    list_filter = ("name",)


admin.site.register(ProfileDailyStats)
admin.site.register(Event)
