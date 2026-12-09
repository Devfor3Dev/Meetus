"""
Orchestration du pipeline : on lance les étapes dans l'ordre en les chronométrant et en les isolant.

Si une étape plante, ça ne bloque pas la suite (par exemple, la purge tourne quand même si le rollup échoue), sauf si elle est marquée `critical`.
On logue tout le déroulement pour pouvoir voir ce qui s'est passé pendant la nuit.
Les étapes sont des fonctions tout court qu'on passe en paramètre (voir `stages.py`).
"""
from __future__ import annotations

import time
import traceback
from collections.abc import Callable
from dataclasses import dataclass, field


@dataclass(frozen=True)
class Stage:
    name: str
    fn: Callable[[dict], dict | None]
    critical: bool = False


@dataclass
class StageResult:
    name: str
    status: str  # ok, failed, skipped
    seconds: float = 0.0
    details: dict = field(default_factory=dict)
    error: str = ""

    def as_dict(self) -> dict:
        return {"name": self.name, "status": self.status, "seconds": round(self.seconds, 3), "details": self.details, "error": self.error}


def run_stages(stages: list[Stage], context: dict, clock: Callable[[], float] = time.monotonic) -> list[StageResult]:
    results: list[StageResult] = []
    blocked = False

    for stage in stages:
        if blocked:
            results.append(StageResult(stage.name, "skipped"))
            continue
        start = clock()

        try:
            details = stage.fn(context) or {}
            results.append(StageResult(stage.name, "ok", clock() - start, details))

        except Exception as exc:  # noqa: BLE001 on évite qu'une étape fasse planter les suivantes

            results.append(StageResult(stage.name, "failed", clock() - start, error="".join(traceback.format_exception_only(type(exc), exc)).strip()))

            if stage.critical:
                blocked = True
    return results


def overall_status(results: list[StageResult]) -> str:

    failed = sum(r.status == "failed" for r in results)
    skipped = sum(r.status == "skipped" for r in results)

    if not failed and not skipped:
        return "ok"
    return "failed" if failed == len(results) else "partial"
