# Messagerie

Côté application : `lib/features/chat/`. Côté serveur : `sandbox/fastapi-auth/app/chat/` (FastAPI, 110 tests qui passent),
avec les mêmes routes à reprendre ensuite dans Django.

## Tester sans Django

```
cd sandbox/fastapi-auth
docker compose up livekit          # serveur d'appels de développement
uvicorn app.main:app --reload --host 0.0.0.0
pytest tests/test_chat.py          # 20 tests : règles, WebSocket, appels, fichiers, push
```

Dans l'application, `chatRepositoryProvider` pointe sur `HttpChatRepository` : il parle à `ApiConfig.baseUrl`, ouvre le
WebSocket `/chat/ws` avec le jeton de session et se reconnecte tout seul. Sur un vrai téléphone, mettez
`LIVEKIT_URL=ws://IP-DE-VOTRE-PC:7880` dans l'environnement de la sandbox (10.0.2.2 ne marche que dans l'émulateur).

## Routes

| Route | Rôle |
| --- | --- |
| `GET /chat/conversations` | liste (aperçu, non-lus, échéance des 24 h, présence). Les discussions expirées ou bloquées n'y sont plus |
| `GET /chat/conversations/{id}/messages?before=&limit=` | messages paginés |
| `POST /chat/conversations/{id}/messages` | envoi (`kind`, `text`, `media_url`, `duration_ms`, `client_id`). Renvoyer le même `client_id` ne double pas |
| `POST .../read`, `DELETE .../messages` | marquer lu, effacer de mon côté seulement |
| `POST .../files` | photo ou vocal, renvoie une URL signée (30 jours) |
| `POST .../calls`, `POST /chat/calls/{id}/accept\|decline\|end` | appels, jeton LiveKit dans la réponse |
| `GET /chat/me`, `GET /chat/avatar/{id}?token=` | ma photo d'inscription et celles des matchs, liens signés (6 h) |
| `POST /chat/devices` | jeton FCM du téléphone |
| `WS /chat/ws?token=` | `message.new`, `message.status`, `typing`, `presence`, `call.invite`, `call.accepted`, `call.declined`, `call.ended` |

Règles côté serveur : seule la fille écrit en premier (`girl_must_start`, 403), dans les 24 h qui suivent le match
(`conversation_expired`, 410) ; les appels s'ouvrent après le premier message ; un appel non décroché au bout de 45 s est manqué.
Bloquer et signaler passent par `/feed/block` et `/feed/report`.

## Appels voix et vidéo

LiveKit (open source, SDK Flutter `livekit_client`). La sandbox signe les jetons, l'application rejoint la salle.
`CallScreen` : micro, caméra, haut-parleur, raccrocher, durée. `IncomingCallScreen` : plein écran, sonne jusqu'à la réponse.
`CallHost` écoute les invitations ; il est déjà dans le `Stack` de `SwipeScreen`.
Quand l'application est fermée, l'invitation passe par une notification push : il faudra ajouter CallKit (iOS) et une
notification plein écran (Android) à `FcmPushSender`.

## Ce qui est fait côté application

- **Liste et discussion** : photo, prénom comme sur la carte, en ligne / vu à…, menu (rechercher, médias, fond d'écran,
  verrouiller, effacer, bloquer, signaler).
- **Bulles** : verre translucide tiré de votre image Pngtree, étirée en 9 parties.
- **Saisie** : emoji, GIF et stickers (GIPHY), pièce jointe, appareil photo, vocal (maintenir, glisser à gauche pour annuler).
- **Emoji** : Fluent 3D (Microsoft, MIT), dans les bulles, la liste **et le champ de saisie** (`ExtendedTextField` +
  `FluentEmojiSpanBuilder` : le texte reste de l'Unicode, l'image remplace l'affichage).
- **Fond d'écran** : images à télécharger depuis les réglages (Picsum par défaut, ou votre catalogue JSON via
  `WALLPAPER_CATALOG_URL`), « Aucun » en noir uni, voile réglable. Plus aucun dégradé.
- **Premier message** : écran vide avec votre Lottie, compte à rebours, rappels locaux à +6 h, +12 h, +20 h, +23 h,
  fenêtre « elle t'attend » à l'ouverture.
- **Genre** : `AuthUser` lit maintenant `gender` et `chatMeProvider` le prend dans la session.
- **Match** : glitch → noir 2 s → musique + animation en boucle, jusqu'à un bouton. L'animation est **votre vidéo elle-même**
  (`assets/video/match_animation.mp4`) : cœur, anneau, confettis, flash et rayons sont ceux de la vidéo, sans rien refaire.
  On en a retiré seulement le titre, le filigrane TikTok, la date, le bouton et les deux photos (effacement par masques,
  fond reconstitué), et la boucle est sans coupure (les 15 premières images sont reprises en fondu à la fin). Par-dessus,
  l'application pose **les vraies photos** (la photo d'inscription de l'utilisatrice via `GET /chat/me`, et celle du match),
  qui suivent la trajectoire mesurée image par image dans la vidéo (elles s'écartent, puis se collent), le texte
  (« Vous avez débloqué / Un nouveau match » puis « Awa et vous / C'est un match ! », fondu à 2,83 s comme dans la vidéo),
  la date et le bouton noir à l'endroit exact de l'original. La vidéo d'origine fait 398 × 642 px : agrandie sur un
  téléphone, elle est un peu moins nette qu'une animation vectorielle.

## À déposer

- `assets/audio/match_song.mp3` : la chanson du match (silence sans elle).
- Vos propres sons dans `assets/audio/chat_send.mp3`, `chat_receive.mp3`, `chat_notify.mp3` (ceux fournis sont des sons Android).
- Clé GIPHY : `--dart-define=GIPHY_API_KEY=...`.

## Réglages natifs

- Android : `INTERNET`, `CAMERA`, `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS`, `BLUETOOTH_CONNECT`, `POST_NOTIFICATIONS`,
  `USE_BIOMETRIC`, récepteurs de `flutter_local_notifications` ; `MainActivity` étend `FlutterFragmentActivity` (`local_auth`).
- iOS : `NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSPhotoLibraryUsageDescription`,
  `NSFaceIDUsageDescription`.
