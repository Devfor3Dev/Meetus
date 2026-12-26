"""Connexions WebSocket ouvertes : qui est en ligne, et à qui envoyer un évènement."""

import contextlib
from collections import defaultdict

import anyio
from fastapi import WebSocket


class Hub:
    def __init__(self) -> None:
        self._sockets: dict[str, set[WebSocket]] = defaultdict(set)

    def connect(self, user_id: str, socket: WebSocket) -> None:
        self._sockets[user_id].add(socket)

    def disconnect(self, user_id: str, socket: WebSocket) -> None:
        self._sockets[user_id].discard(socket)
        if not self._sockets[user_id]:
            del self._sockets[user_id]

    def is_online(self, user_id: str) -> bool:
        return user_id in self._sockets

    async def send(self, user_id: str, event: dict[str, object]) -> None:
        for socket in list(self._sockets.get(user_id, ())):
            try:
                await socket.send_json(event)
            except Exception:
                self.disconnect(user_id, socket)

    def publish(self, user_id: str, event: dict[str, object]) -> None:
        """Depuis une route synchrone (exécutée dans un thread)."""
        with contextlib.suppress(RuntimeError):
            anyio.from_thread.run(self.send, user_id, event)
