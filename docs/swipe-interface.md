# Interface de swipe

L'écran `SwipeScreen` (`lib/features/swipe/`) est l'accueil de l'application une fois le profil créé.

## Ce que fait chaque geste

- **Carte fixe.** Elle ne suit pas le doigt, ne se balade pas dans tous les sens, et rien ne se teinte ni ne s'écrit pendant le geste.
  Un geste horizontal (ou un bouton) la fait partir sur le côté, à droite pour « j'aime », à gauche pour « passer », et la suivante est déjà là.
- **Appui sur le média** : met la vidéo en pause ou la relance. Le son est coupé par défaut, un bouton le réactive.
- **Glisser vers le haut** (ou la flèche près du nom) : ouvre la fiche complète, avec toutes les vidéos, les photos, la bio et les intérêts.
- **Trois points** sur la carte : signaler ou bloquer. **Filtres** dans l'en-tête : âge, profils vérifiés, filières. Le genre n'est pas un filtre : un garçon ne voit que des filles et inversement.
- Pour les lecteurs d'écran, la carte expose les actions « J'aime », « Passer » et « Voir le profil complet » : le swipe n'est pas la seule voie.

## Les cinq boutons

Sous la carte, de gauche à droite : **Passer** (gros), **Retour**, **Boost**, **Super like** (petits), **J'aime** (gros).
Retour annule le dernier choix, Boost pousse le profil pendant 30 minutes (une confirmation est demandée), Super like affiche ce qu'il en reste
aujourd'hui. Hors ligne, Retour fonctionne pour un choix qui n'est pas encore parti ; Super like et Boost demandent du réseau.

Le **badge** à côté du nom est une coche dont la couleur dépend du statut, décidé par le serveur : vérifié (bleu), premium (argent), gold (or),
équipe Loveline (rose flamme). Le libellé est lu par les lecteurs d'écran et s'affiche en appui long.

## Où déposer les lotties (`assets/lottie/`, en `.lottie` ou `.json`)

| Nom | Usage |
| --- | --- |
| `btn_pass`, `btn_rewind`, `btn_boost`, `btn_super`, `btn_like` | Un par bouton, joué une fois au toucher. **La première image doit montrer l'état de repos** : c'est ce qu'on voit tout le temps. |
| `match` | Écran « C'est un match ! », joué une fois |

Tant qu'un fichier manque, l'icône Material du bouton fait un petit rebond à la place : le bouton répond déjà.

## Données et réseau

La data coûte cher : une vidéo regardée en boucle n'est téléchargée qu'une fois (cache disque de 60 fichiers, trois jours), les trois profils d'après ont leur média
préchargé, et seuls **deux** lecteurs vidéo existent à la fois (la carte courante et la suivante). Les choix se font sans attendre le serveur et sont mis en file
s'il n'y a pas de réseau (la file survit à la fermeture de l'application). Les signaux d'usage (vidéo lue, pause, durée d'attention) partent par paquets, avec un identifiant
créé par l'application : renvoyer un paquet ne crée pas de doublon.

## Voir l'écran sans serveur

`flutter run --dart-define=FEED_DEMO=true` charge douze profils fictifs (cartes avec dégradé et initiale, un super like reçu, un match sur un like sur trois, un super like
et un boost par session). Les profils réels, avec leurs vidéos, viennent de `GET /feed/` (voir `docs/data/pipeline-donnees.md`).
