"""Exécute les analyseurs disponibles et transmet leurs signaux aux règles de modération."""
from __future__ import annotations

import logging
from collections.abc import Collection, Mapping, Sequence
from dataclasses import dataclass
from typing import Any, Protocol

from .moderation import DEFAULT_POLICY, Policy, decide
from .contracts import Decision

log = logging.getLogger(__name__)


class Analyzer(Protocol):
    name: str
    provides: frozenset[str]

    def analyze(self, subject: Any) -> Mapping[str, float]: ...


@dataclass(frozen=True)
class PipelineResult:
    signals: dict[str, float]
    failed: tuple[str, ...]
    decision: Decision


def run(
    subject: Any,
    analyzers: Sequence[Analyzer],
    policy: Policy = DEFAULT_POLICY,
    *,
    require_face: bool = False,
    required_signals: Collection[str] = (),
) -> PipelineResult:
    """Exécute les analyseurs sans arrêter les autres en cas d'erreur.

    Les signaux attendus d'un analyseur en échec, ainsi que ceux de `required_signals`, sont
    transmis aux règles de modération. Un signal manquant envoie le contenu en revue.
    """
    signals: dict[str, float] = {}
    failed: list[str] = []
    expected: set[str] = set(required_signals)
    for analyzer in analyzers:
        expected |= analyzer.provides
        try:
            signals.update(analyzer.analyze(subject))
        except Exception:
            # Le contenu part en revue via `expected`; l'exception complète reste dans les logs.
            log.exception("analyseur en échec : %s", analyzer.name)
            failed.append(analyzer.name)
    decision = decide(signals, policy, expected=expected, require_face=require_face)
    return PipelineResult(signals, tuple(failed), decision)
