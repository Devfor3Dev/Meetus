# Création du profil : parcours, API et fichiers à déposer

Ce document décrit ce que fait l'application après la connexion, ce que le serveur reçoit, et surtout **où déposer les logos, les lotties et les icônes**.

## Le parcours

Une seule route (`/setup`) héberge toutes les étapes. Chacune est un écran à part avec sa barre de progression, un retour possible, et la réponse est gardée sur l'appareil : si la personne ferme l'application, elle reprend là où elle s'est arrêtée.

| # | Étape | Ce que la personne fait | Ce qui part au serveur |
| --- | --- | --- | --- |
| 0 | Avertissement | Lit que tout sera vérifié avec un document | rien |
| 1 | Genre | Fille ou garçon | `gender` : `F` ou `M` |
| 2 | Date de naissance | Trois roues jour, mois, année. 18 ans minimum | `age` seulement, jamais la date |
| 3 | Filière | Touche sa faculté, puis choisit sa filière | `filiere` : l'identifiant, rien d'autre |
| 4 | Centres d'intérêt | 3 à 10, dont des « camps » à prendre | `interests` : liste d'identifiants |
| 5 | Vidéos | 1 à 5, 20 s et 20 Mo max, MP4, MOV, M4V | un envoi par vidéo |
| 6 | Photos | 1 à 5, 10 Mo max, JPG, PNG, GIF | un envoi par photo |
| 7 | Bio | 10 à 500 caractères | `bio` |
| 8 | Vérification | Type de document, 1 ou 2 photos. Peut être reportée | un envoi, ou `defer` |
| 9 | Bienvenue | Lottie et confettis, puis l'accueil | `profile/complete` |

L'accueil est un écran noir tant que le fil de swipe n'existe pas.

### L'âge reste à jour tout seul

La date de naissance reste sur l'appareil (stockage sécurisé). Au démarrage et à chaque retour dans l'application, `AgeSyncService` recalcule l'âge et appelle `PATCH /me/profile {"age": n}` **seulement s'il a changé** depuis le dernier envoi confirmé. Un anniversaire est donc pris en compte à la première ouverture qui suit, sans appel les autres jours. Si le serveur est injoignable, l'application réessaie au retour suivant.

Limite à connaître : si la personne réinstalle l'application, la date de naissance n'existe plus sur le nouvel appareil et l'âge ne peut plus être recalculé. Le serveur garde le dernier âge reçu. Pour pallier, il faudrait stocker la date côté serveur (le modèle Django a déjà `birth_day`).

## L'API (serveur d'essai)

Tout demande un `Authorization: Bearer ...`. Les erreurs ont la forme habituelle `{"error": {"code", "message"}}`.

| Appel | Entrée | Réponse |
| --- | --- | --- |
| `PATCH /me/profile` | un ou plusieurs de `gender`, `age` (18 à 99), `filiere`, `interests` (3 à 10 identifiants connus, sans doublon), `bio` | 200 `user` |
| `POST /me/media` | formulaire : `kind` (`video` ou `photo`) et `file` | 201 `{"id", "kind", "url"}` |
| `GET /me/media/{id}` | | le fichier, pour son propriétaire seulement |
| `DELETE /me/media/{id}` | | 204 |
| `POST /me/verification` | formulaire : `doc_type` (`student_card`, `registration_form`, `course_sheet`, `other`) et `file` | 201 `{"id", "doc_type"}`, le compte passe en `pending` |
| `DELETE /me/verification/{id}` | | 204 |
| `POST /me/verification/defer` | | 200 `{"verification_status": "deferred", "deadline"}`. Le compte à rebours de 7 jours démarre et ne repart pas de zéro |
| `POST /me/profile/complete` | | 200 `{"profile_complete": true}`, ou 422 `profile_incomplete` avec la liste de ce qui manque |

Codes d'erreur ajoutés : `file_too_large` (413), `unsupported_media` (415), `video_too_long` (422), `media_limit_reached` (409), `profile_incomplete` (422).

Le serveur ne fait pas confiance à l'application : il relit le type réel du fichier d'après ses premiers octets (une page PHP renommée `.jpg` est refusée), lit la durée d'une vidéo dans le fichier, et plafonne la lecture à la taille autorisée plus un octet.

**À aligner côté Django.** Le modèle actuel n'accepte que PNG, JPG et WEBP à 5 Mo pour les photos et ne connaît pas les vidéos. Il faut passer à JPG, JPEG, PNG et GIF jusqu'à 10 Mo, ajouter les vidéos (MP4, MOV, M4V, 20 s, 20 Mo), le champ `age` (ou la date), `filiere` et la table des centres d'intérêt, qui reçoivent des identifiants (slugs) stables. En production, la durée des vidéos se contrôle avec `ffprobe` et les fichiers vont dans un stockage objet, pas sur le disque du serveur.

## Où déposer les fichiers

Rien à coder : l'application cherche les fichiers par leur nom et, tant qu'ils n'existent pas, affiche un repli propre (monogramme, icône Material, cœur). Après avoir ajouté des fichiers, fais un redémarrage complet (pas un hot reload).

### Logos des facultés : `assets/images/faculties/`

Un fichier par faculté, nommé avec son identifiant : `flesh`, `fdsp`, `faseg`, `fast`, `fss`, `isma`, `ispau`. Extensions acceptées : `.png`, `.webp`, `.jpg`, `.jpeg`, `.svg`. Le logo est affiché dans un cercle sur fond blanc : fournis-le carré, avec un peu de marge, 256 × 256 px ou plus.

Les logos sont **embarqués dans l'application** et non servis par le serveur : ils changent presque jamais, s'affichent sans réseau ni délai, et le serveur n'a besoin que de l'identifiant de la filière.

Pour ajouter ou corriger une faculté ou une filière, modifie `lib/features/profile_setup/domain/faculty_catalog.dart` (un seul fichier). Ne renomme pas un identifiant déjà envoyé au serveur. La liste actuelle vient de la présentation publique de l'université et doit être validée avec la liste officielle.

### Lotties : `assets/lottie/`

Dépose `nom.lottie` ou `nom.json`, le premier qui existe est utilisé.

| Nom | Où il s'affiche |
| --- | --- |
| `boy_and_girl` | Étape du genre, en haut (déjà fourni) |
| `icon_video` | Case vide de la grille des vidéos (environ 52 × 52) |
| `icon_photo` | Case vide de la grille des photos (environ 52 × 52) |
| `icon_document` | Case vide de l'envoi du document (environ 52 × 52) |
| `welcome` | Écran de bienvenue, sans répétition, avec les confettis par-dessus |

Le fichier `boy_and_girl` fourni était une séquence de 50 images WebP rangée dans un dossier `i/` alors que le JSON pointait vers `images/`. Il a été converti en un JSON autonome (images intégrées) et réduit à 70 % (511 × 413) pour limiter la mémoire : une séquence d'images se décode en entier. Un lottie vectoriel serait bien plus léger.

### Icônes du genre : `assets/icons/`

`gender_female.svg` ou `.png`, et `gender_male.svg` ou `.png`. Taille d'affichage : 52 × 52 dp. Un SVG garde sa netteté à toutes les densités.

### Noms des identifiants et des fichiers

Les noms de fichiers et de lotties sont définis dans `lib/core/constants/app_assets.dart`.

## La lueur d'arrière-plan

`GlowBackground` (`lib/core/widgets/glow_background.dart`) pose la lueur derrière les écrans d'authentification et de création du profil. Elle est mesurée sur tes captures (PyCharm, YouTube, barre de recherche de Windows 11) : une tache qui part du bord haut et s'éteint avant le milieu de l'écran, avec un reflet plus clair qui se déplace en sens inverse. Les couleurs viennent de `LovelineColors` (`glowPrimary`, `glowSecondary` et leurs opacités), en bordeaux et rose flamme, et ont une version pour le thème clair. Pour la rendre plus ou moins forte, modifie `glowPrimaryAlpha` et `glowSecondaryAlpha` dans `loveline_colors.dart`.
