from django.contrib import admin
from django.contrib.auth.admin import UserAdmin
from .models import CustomUser, Filiere, Interest, ProfileMedia


@admin.register(CustomUser)
class CustomUserAdmin(UserAdmin):
    model = CustomUser

    list_display = ("username", "email", "gender", "age", "filiere", "status", "verification_status", "is_staff")

    list_filter = ("gender", "filiere", "status", "verification_status", "profile_complete", "is_team_member", "is_active")
    search_fields = ("username", "email", "filiere__name")

    fieldsets = UserAdmin.fieldsets + (
        ("Profil", {"fields": (
            "birth_day", "age", "gender", "filiere", "interests",
            "bio", "status", "profile_picture",
            "verification_status", "verification_deadline", "profile_complete", "is_team_member",
        )}),
    )

    add_fieldsets = UserAdmin.add_fieldsets + (
        ("Profil", {"fields": (
            "email", "birth_day", "gender", "filiere", "interests",
            "bio", "status", "profile_picture",
        )}),
    )

    # Double liste pour choisir plusieurs intérêts
    filter_horizontal = ("interests",)


@admin.register(Filiere)
class FiliereAdmin(admin.ModelAdmin):
    search_fields = ("name",)


@admin.register(Interest)
class InterestAdmin(admin.ModelAdmin):
    search_fields = ("name",)

@admin.register(ProfileMedia)
class ProfileMediaAdmin(admin.ModelAdmin):
    list_display = ("user", "kind", "position", "status", "duration_ms", "size_bytes", "created_at")
    list_filter = ("kind", "status")
    readonly_fields = ("failure_code", "duration_ms", "size_bytes", "created_at")
