from django.urls import path

from . import views

app_name = "feed"

urlpatterns = [
    path("", views.feed, name="feed"),
    path("swipes/", views.swipe, name="swipe"),
    path("preferences/", views.preferences, name="preferences"),
    path("entitlements/", views.entitlements, name="entitlements"),
    path("rewind/", views.rewind, name="rewind"),
    path("boost/", views.boost, name="boost"),
    path("block/", views.block, name="block"),
    path("report/", views.report, name="report"),
]
