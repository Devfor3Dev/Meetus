# Contrat d'authentification entre l'application et le backend

Ce document décrit ce que l'application mobile attend du backend pour l'inscription et la connexion. Il reprend le contrat de l'application de bus (`/auth/check-email`, `/auth/register`, `/auth/login`, `/auth/refresh`, `/auth/me`, code de vérification par e-mail) et y ajoute Google, Facebook et le prénom et le nom séparés. Le serveur d'essai de [sandbox/fastapi-auth](../../../Documents/loveline%20(1)/repo/sandbox/fastapi-auth/README.md) l'implémente en entier, avec des tests. L'équipe Django peut s'en servir comme référence.

## Les parcours

Inscription et connexion par e-mail passent toutes deux par un code à six chiffres envoyé par e-mail. L'application ouvre la messagerie, la personne copie le code, revient et le colle. Le bouton « Ouvrir Loveline » de l'e-mail pointe vers `GET /auth/otp/open`, qui ouvre `loveline://otp` pour ramener dans l'application (il ne confirme rien).

**Inscription.** L'application demande l'adresse, appelle `check-email`, puis `register` avec le prénom, le nom et le mot de passe. Le serveur crée le compte non vérifié et envoie le code. L'application appelle `otp/verify` : si le code est bon, l'adresse est confirmée et la session s'ouvre. L'application ne garde plus le mot de passe en mémoire.

**Connexion.** Compte vérifié : `login` contrôle le mot de passe, répond 202 et envoie un code. `otp/verify` ouvre ensuite la session. Le mot de passe ne suffit pas, et le code seul non plus.

**Compte existant mais non vérifié.** L'application appelle `otp/resend`, le serveur envoie un code d'inscription, puis `otp/verify` confirme l'adresse. Il n'y a pas de mot de passe à redemander : le code prouve l'adresse.

Pour Google et Facebook, l'application obtient un jeton chez le fournisseur et l'envoie au serveur, qui le vérifie auprès du fournisseur et ouvre la session. Si le prénom et le nom manquent, la réponse porte `needs_identity: true` et l'application les demande avant la création du profil.

Une fois la session ouverte, `user.profile_complete` dit à l'application si elle doit lancer la création du profil (voir [profil-et-medias.md](profil-et-medias.md)).

## Les appels

| Appel | Entrée | Réponse |
| --- | --- | --- |
| `POST /auth/check-email` | `{"email"}` | 200 `{"exists", "is_verified"}` |
| `POST /auth/register` | `{"email", "first_name", "last_name", "password"}` | 202, le compte est créé non vérifié et le code part |
| `POST /auth/login` | `{"email", "password"}` | 202 `{"otp_required": true}` et le code part. Pas de session à ce stade |
| `POST /auth/otp/verify` | `{"email", "code"}` | 200 `{"access_token", "token_type", "expires_in", "user"}` plus le cookie `refresh_token`. 400 `invalid_otp` ou `otp_expired`, 429 `too_many_otp_attempts` |
| `POST /auth/otp/resend` | `{"email"}` | 202, toujours la même réponse |
| `GET /auth/otp/open` | aucune | 200, page HTML qui redirige vers `loveline://otp` |
| `POST /auth/google` | `{"id_token"}` | 200 avec `access_token`, `token_type`, `expires_in` et `user`, plus le cookie |
| `POST /auth/facebook` | `{"access_token"}` | comme Google |
| `POST /auth/refresh` | cookie `refresh_token` | 200 `{"access_token", ...}` et le cookie remplacé |
| `POST /auth/logout` | cookie `refresh_token` | 204, session révoquée, cookie effacé |
| `GET /auth/me` | en-tête `Authorization: Bearer ...` | 200 `user` |
| `PATCH /auth/me` | Bearer et `{"first_name", "last_name"}` | 200 `user` |

L'objet `user` contient `id`, `email`, `first_name`, `last_name`, `is_verified`, `needs_identity`, `profile_complete`, `gender`, `age`, `filiere`, `interests`, `verification_status` et `verification_deadline`.

## Les erreurs

Toutes les erreurs ont la forme `{"error": {"code": "...", "message": "..."}}`, et le code ne change jamais. L'application affiche ses propres messages à partir des codes qu'elle connaît.

| Code | Statut | Sens |
| --- | --- | --- |
| `invalid_credentials` | 401 | e-mail inconnu ou mot de passe faux, indiscernables l'un de l'autre |
| `email_not_verified` | 403 | mot de passe bon mais adresse jamais confirmée (l'application passe alors par `otp/resend`) |
| `invalid_otp` | 400 | code faux, déjà utilisé, ou aucun code en cours. Réponse identique pour une adresse inconnue |
| `otp_expired` | 400 | le code a plus de dix minutes |
| `too_many_otp_attempts` | 429 | cinq codes faux : le code est brûlé, même le bon est refusé |
| `too_many_attempts` | 429 | compte verrouillé après cinq échecs |
| `email_already_registered` | 409 | inscription sur une adresse déjà vérifiée |
| `email_domain_not_allowed` | 403 | domaine hors de la liste de l'établissement |
| `weak_password` | 422 | mot de passe hors de 8 à 128 caractères |
| `validation_error` | 422 | champ invalide, par exemple un prénom avec un chiffre |
| `invalid_provider_token` | 401 | jeton Google ou Facebook refusé |
| `provider_email_missing` | 422 | le fournisseur n'a pas donné d'adresse e-mail |
| `account_exists_other_method` | 409 | connexion Facebook sur une adresse déjà inscrite |
| `invalid_refresh_token` | 401 | session expirée ou révoquée |
| `unauthorized` | 401 | jeton d'accès absent ou invalide |

## Ce que le backend doit garantir

Le jeton de renouvellement ne figure jamais dans le corps d'une réponse. Il voyage dans un cookie HttpOnly, SameSite Strict, au chemin `/auth`, que le cookie jar de l'application garde et renvoie seul. Il ne sert qu'une fois : chaque renouvellement le remplace, et si un jeton déjà utilisé revient, toute la session est révoquée.

Les jetons Google et Facebook sont contrôlés auprès du fournisseur, y compris l'application destinataire : un jeton émis pour une autre application doit être refusé. Une connexion Google peut être rattachée à un compte existant portant la même adresse, parce que Google garantit l'adresse. Une connexion Facebook ne l'est jamais, parce que Facebook ne garantit rien : elle répond `account_exists_other_method`.

Le code est à usage unique, expire au bout de dix minutes, accepte cinq essais, et un nouveau code annule le précédent. Il n'est jamais stocké en clair : on garde une empreinte HMAC signée avec la clé du serveur, parce que six chiffres se retrouvent vite à partir d'une empreinte simple. Un compte vérifié ne reçoit un code de connexion qu'après un mot de passe accepté : `otp/resend` ne le contourne pas.

## Un compromis à connaître

`check-email` révèle si une adresse a un compte, parce que l'écran de saisie doit savoir s'il propose l'inscription ou la connexion. Dans une application de rencontre, savoir qu'une personne y est inscrite est une information sensible. Le serveur d'essai limite le risque en gardant `otp/resend` muet, mais l'équipe devrait décider si ce compromis lui convient, ou ajouter une limitation de débit devant cet appel.
