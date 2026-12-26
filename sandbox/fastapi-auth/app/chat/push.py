"""Notifications push : en console pour les essais, via Firebase (FCM) pour de vrai."""

import logging
from typing import Protocol

import requests
from google.auth.transport.requests import Request as GoogleRequest
from google.oauth2 import service_account

from app.config import Settings

log = logging.getLogger("loveline.push")


class PushSender(Protocol):
    def send(self, tokens: list[str], title: str, body: str, data: dict[str, str]) -> None: ...


class ConsolePushSender:
    def send(self, tokens: list[str], title: str, body: str, data: dict[str, str]) -> None:
        log.info("PUSH vers %d téléphone(s) : %s - %s %s", len(tokens), title, body, data)


class FcmPushSender:
    """Firebase Cloud Messaging (API HTTP v1). Demande le compte de service du projet Firebase."""

    _SCOPE = "https://www.googleapis.com/auth/firebase.messaging"

    def __init__(self, project_id: str, credentials_file: str) -> None:
        self._project_id = project_id
        self._credentials = service_account.Credentials.from_service_account_file(
            credentials_file, scopes=[self._SCOPE]
        )

    def send(self, tokens: list[str], title: str, body: str, data: dict[str, str]) -> None:
        if not self._credentials.valid:
            self._credentials.refresh(GoogleRequest())
        url = f"https://fcm.googleapis.com/v1/projects/{self._project_id}/messages:send"
        headers = {"Authorization": f"Bearer {self._credentials.token}"}
        for token in tokens:
            message = {
                "token": token,
                "notification": {"title": title, "body": body},
                "data": data,
                "android": {"priority": "HIGH"},
            }
            response = requests.post(url, headers=headers, json={"message": message}, timeout=8)
            if response.status_code >= 400:
                log.warning("FCM %s : %s", response.status_code, response.text[:200])


def make_push_sender(settings: Settings) -> PushSender:
    if settings.fcm_project_id and settings.fcm_credentials_file:
        return FcmPushSender(settings.fcm_project_id, settings.fcm_credentials_file)
    return ConsolePushSender()
