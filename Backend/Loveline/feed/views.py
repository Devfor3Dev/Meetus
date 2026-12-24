"""Points d'entrée JSON du swipe. Minces : ils valident l'entrée, appellent un service, formatent la sortie."""
from __future__ import annotations

from django.conf import settings
from django.http import JsonResponse

from Loveline.api import ApiError, json_endpoint, read_json

from . import selectors, serializers, services


def _int(value, name: str, *, minimum: int, maximum: int | None = None) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < minimum or (maximum is not None and value > maximum):
        raise ApiError("validation_error", f"{name} est invalide.", 422)
    return value


def _service_call(fn, *args, **kwargs):
    try:
        return fn(*args, **kwargs)
    except services.FeedError as exc:
        raise ApiError(exc.code, exc.message, exc.status) from exc


@json_endpoint("GET")
def feed(request):
    """GET /feed/?size=10 : le prochain paquet de profils. Appelé quand il en reste trois à montrer."""
    try:
        size = int(request.GET.get("size", settings.FEED_SIZE))
    except ValueError as exc:
        raise ApiError("validation_error", "size doit être un entier.", 422) from exc
    if not 1 <= size <= 20:
        raise ApiError("validation_error", "size doit être entre 1 et 20.", 422)

    page = services.build_feed(request.user, size=size)
    absolute = request.build_absolute_uri
    url_for = lambda f: absolute(f.url)  # noqa: E731
    return JsonResponse(
        {
            "request_id": str(page.request_id),
            "items": [serializers.item_payload(it, url_for) for it in page.items],
        }
    )


@json_endpoint("POST")
def swipe(request):
    """POST /feed/swipes/ {"impression_id", "decision": "like"|"pass"|"super_like", "dwell_ms"?}"""
    body = read_json(request)
    impression_id = _int(body.get("impression_id"), "impression_id", minimum=1)
    dwell = body.get("dwell_ms")
    if dwell is not None:
        dwell = _int(dwell, "dwell_ms", minimum=0, maximum=3_600_000)
    result = _service_call(services.record_swipe, request.user, impression_id, body.get("decision"), dwell)
    return JsonResponse({"matched": result.matched, "match_id": result.match_id})


@json_endpoint("GET", "PUT")
def preferences(request):
    """GET/PUT /feed/preferences/ : filtres du swipe (âge, profils vérifiés, filières)."""
    pref = selectors.get_or_create_preference(request.user)
    if request.method == "PUT":
        body = read_json(request)
        # Le genre n'est pas un filtre : une éventuelle clé `interested_in` est ignorée (voir policy.opposite_gender).
        age_min = _int(body.get("age_min", pref.age_min), "age_min", minimum=18, maximum=35)
        age_max = _int(body.get("age_max", pref.age_max), "age_max", minimum=18, maximum=35)
        if age_min > age_max:
            raise ApiError("validation_error", "age_min doit être <= age_max.", 422)
        only_verified = body.get("only_verified", pref.only_verified)
        if not isinstance(only_verified, bool):
            raise ApiError("validation_error", "only_verified doit être un booléen.", 422)
        pref.age_min, pref.age_max, pref.only_verified = age_min, age_max, only_verified
        pref.save()
        if "filieres" in body:
            slugs = body["filieres"]
            if not isinstance(slugs, list) or not all(isinstance(s, str) for s in slugs):
                raise ApiError("validation_error", "filieres doit être une liste d'identifiants.", 422)
            from users.models import Filiere

            pref.filieres.set(Filiere.objects.filter(slug__in=slugs))
    return JsonResponse(
        {
            "age_min": pref.age_min,
            "age_max": pref.age_max,
            "only_verified": pref.only_verified,
            "filieres": list(pref.filieres.values_list("slug", flat=True)),
        }
    )


@json_endpoint("POST")
def block(request):
    body = read_json(request)
    _service_call(services.block_user, request.user, _int(body.get("user_id"), "user_id", minimum=1))
    return JsonResponse({"blocked": True})


@json_endpoint("POST")
def report(request):
    body = read_json(request)
    _service_call(
        services.report_user,
        request.user,
        _int(body.get("user_id"), "user_id", minimum=1),
        str(body.get("reason", "")),
        str(body.get("details", "")),
    )
    return JsonResponse({"reported": True}, status=201)


@json_endpoint("POST")
def rewind(request):
    """POST /feed/rewind/ : annule le dernier swipe et rend le profil `{"item": {...}}`."""
    item = _service_call(services.rewind, request.user)
    absolute = request.build_absolute_uri
    return JsonResponse({"item": serializers.item_payload(item, lambda f: absolute(f.url))})


@json_endpoint("POST")
def boost(request):
    """POST /feed/boost/ : pousse le profil pendant quelques minutes."""
    started = _service_call(services.activate_boost, request.user)
    return JsonResponse({"active_until": started.ends_at.isoformat()}, status=201)


@json_endpoint("GET")
def entitlements(request):
    """GET /feed/entitlements/ : abonnement, droits et quotas restants."""
    return JsonResponse(services.entitlements_for(request.user))
