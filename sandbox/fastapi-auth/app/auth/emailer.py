"""Envoi du courriel qui contient le code de vérification.

L'API d'essai se contente de l'écrire dans la console : copie le code affiché et colle-le
dans l'application. Un vrai envoi (SMTP, service transactionnel) viendra le remplacer ;
le courriel doit alors contenir le code en gros et le bouton « Ouvrir Loveline » (`link`),
qui ramène dans l'application.
"""

import logging
from typing import Protocol

logger = logging.getLogger("loveline.email")


class EmailSender(Protocol):
    def send_otp(self, to: str, first_name: str, code: str, link: str) -> None: ...


class ConsoleEmailSender:
    def send_otp(self, to: str, first_name: str, code: str, link: str) -> None:
        logger.warning(
            "Code de vérification pour %s (%s) : %s | ouvrir l'app : %s",
            to,
            first_name,
            code,
            link
        )
