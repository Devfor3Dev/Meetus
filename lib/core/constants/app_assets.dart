/// Chemins des ressources embarquées.
abstract final class AppAssets {
  static const String _onboardingDir = 'assets/images/onboarding';

  /// Photo plein écran d'une diapositive d'onboarding, numérotée à partir de 1.
  /// Si le fichier est absent, l'écran affiche un fond dégradé à la place.
  static String onboardingSlide(int number) =>
      '$_onboardingDir/slide_$number.jpg';

  /// Logo de loveline : `assets/images/brand/logo.png`.
  /// Voir BrandLogo
  static const String brandLogo = 'assets/images/brand/logo.png';

  /// Logos officiels des fournisseurs de connexion
  static const String googleLogo = 'assets/images/brand/google.png';
  static const String facebookLogo = 'assets/images/brand/facebook.png';

  /// Lotties : dépose `nom.lottie` ou `nom.json` dans `assets/lottie/`.
  static const String lottieGender = 'gender_selection';
  static const String lottieEmail = 'email';
  static const String lottieLoader = 'loader';
  static const String lottieVideoIcon = 'icon_video';
  static const String lottiePhotoIcon = 'icon_photo';
  static const String lottieDocumentIcon = 'icon_document';
  static const String lottieWelcome = 'welcome';
  static const String lottieInterests = 'interests';

  /// Chemin relatif à `assets/` attendu par le plugin dotLottie.
  static String dotLottieSource(String name) => 'lottie/$name.lottie';

  /// Avatars / images pour le choix du genre :
  static const String boyAvatar = 'assets/images/gender/boy.png';
  static const String girlAvatar = 'assets/images/gender/girl.png';

  /// Anciens lotties de boutons, plus utilisés par le swipe (voir les `pop*` plus bas).
  static const String lottieBtnPass = 'btn_pass';
  static const String lottieBtnLike = 'btn_like';
  static const String lottieBtnRewind = 'btn_rewind';
  static const String lottieBtnSuper = 'btn_super';
  static const String lottieBtnBoost = 'btn_boost';
  static const String lottieMatch = 'match';

  /// Animations jouées au milieu de l'écran à chaque swipe ou appui sur un bouton
  /// (voir ReactionBurst). Animations de useAnimations (MIT, `assets/lottie/LICENSE-useanimations.txt`), recolorées aux teintes des boutons. Pour en changer, remplacez le fichier en gardant le nom.
  static const String popLike = 'assets/lottie/pop_like.json';
  static const String popPass = 'assets/lottie/pop_pass.json';
  static const String popSuper = 'assets/lottie/pop_super.json';
  static const String popBoost = 'assets/lottie/pop_boost.json';
  static const String popRewind = 'assets/lottie/pop_rewind.json';

  /// Les cinq boutons ronds, découpés dans la planche de référence (dégradé dans le rond,
  /// pictogramme blanc). PNG transparents de 256 px.
  /// Icônes de la barre du bas, en SVG (Tabler Icons, licence MIT : `assets/icons/nav/LICENSE-tabler-icons.txt`).
  /// Elles se teintent par code, un seul fichier par icône.
  static const String navSwipe = 'assets/icons/nav/nav_flame.svg';
  static const String navExplore = 'assets/icons/nav/nav_layout_grid.svg';
  static const String navMessages = 'assets/icons/nav/nav_messages.svg';
  static const String navProfile = 'assets/icons/nav/nav_user.svg';

  static const String swipePassButton = 'assets/icons/swipe_pass.png';
  static const String swipeLikeButton = 'assets/icons/swipe_like.png';
  static const String swipeRewindButton = 'assets/icons/swipe_rewind.png';
  static const String swipeSuperButton = 'assets/icons/swipe_super.png';
  static const String swipeBoostButton = 'assets/icons/swipe_boost.png';

  /// Icônes de choix du genre : `assets/icons/gender_female.svg|png` et `gender_male.svg|png`.
  static const String iconGenderFemale = 'gender_female';
  static const String iconGenderMale = 'gender_male';

  /// Dossier des logos de facultés : `assets/images/faculties/<id>.png|webp|jpg|svg`.
  static const String facultiesDir = 'assets/images/faculties';

  const AppAssets._();
}

/// Clés de stockage local. Les secrets vont dans [SecureStorageService],
/// les indicateurs d'interface dans [LocalPreferencesService].
abstract final class AppStorageKeys {
  static const String hasSeenOnboarding = 'has_seen_onboarding';
  static const String secureAuthToken = 'secure_auth_token';
  static const String secureNeedsIdentity = 'secure_needs_identity';
  static const String secureNeedsProfile = 'secure_needs_profile';
  static const String secureBirthDate = 'secure_birth_date';
  static const String profileDraft = 'profile_draft';
  static const String profileMedia = 'profile_media';
  static const String lastSyncedAge = 'last_synced_age';
  static const String swipeOutbox = 'swipe_outbox';
  static const String eventOutbox = 'event_outbox';

  const AppStorageKeys._();
}
