import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/di/injection.dart';
import 'package:loveline/core/storage/auth_session_store.dart';
import 'package:loveline/core/storage/current_user_profile.dart';
import 'package:loveline/core/storage/local_preferences_service.dart';
import 'package:loveline/core/storage/secure_storage_service.dart';
import 'package:loveline/features/auth/data/auth_repository.dart';
import 'package:loveline/features/auth/data/mail_app_launcher.dart';
import 'package:loveline/features/auth/data/verification_deep_link_service.dart';
import 'package:loveline/features/auth/domain/auth_exception.dart';
import 'package:loveline/features/auth/domain/auth_user.dart';
import 'package:loveline/features/profile_setup/data/age_sync_service.dart';
import 'package:loveline/features/swipe/data/event_tracker.dart';
import 'package:loveline/features/swipe/data/media_cache.dart';
import 'package:loveline/features/swipe/data/swipe_outbox.dart';
import 'package:loveline/features/swipe/data/swipe_repository.dart';
import 'package:loveline/features/swipe/domain/feed_preferences.dart';
import 'package:loveline/features/swipe/domain/swipe_exception.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';
import 'package:loveline/features/profile_setup/data/media_picker.dart';
import 'package:loveline/features/profile_setup/data/profile_draft_store.dart';
import 'package:loveline/features/profile_setup/data/profile_repository.dart';
import 'package:loveline/features/profile_setup/domain/gender.dart';
import 'package:loveline/features/profile_setup/domain/media_rules.dart';
import 'package:loveline/features/profile_setup/domain/profile_exception.dart';
import 'package:loveline/features/profile_setup/domain/verification_document.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stockage sécurisé en mémoire : les tests n'ont pas accès au Keystore.
class InMemorySecureStorage extends SecureStorageService {
  final Map<String, String> data = {};

  @override
  Future<void> write({required String key, required String value}) async => data[key] = value;

  @override
  Future<String?> read({required String key}) async => data[key];

  @override
  Future<void> delete({required String key}) async => data.remove(key);
}

/// Doublure du dépôt d'authentification : ouvre une vraie session dans le magasin,
/// comme le ferait le dépôt réel, pour que le routeur réagisse comme en production.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository(this.store);

  final AuthSessionStore store;

  /// Code que le faux serveur accepte.
  static const String validCode = '123456';

  EmailCheckResult emailCheck = const EmailCheckResult(exists: false, isVerified: false);
  AuthUser socialUser = const AuthUser(
    id: 'social-1',
    email: 'awa@exemple.tg',
    isVerified: true,
    needsIdentity: true,
  );

  AuthException? checkError;
  AuthException? registerError;
  AuthException? loginError;
  AuthException? otpError;
  Object? socialError;
  AuthException? identityError;

  final List<String> loginPasswords = [];
  final List<String> otpCodes = [];
  int registerCalls = 0;
  int resendCalls = 0;
  int saveIdentityCalls = 0;
  int logoutCalls = 0;
  String? lastRegisterPassword;

  @override
  Future<EmailCheckResult> checkEmailExists(String email) async {
    if (checkError != null) throw checkError!;
    return emailCheck;
  }

  @override
  Future<void> register({
    required String email,
    required String firstName,
    required String lastName,
    required String password,
  }) async {
    registerCalls++;
    lastRegisterPassword = password;
    if (registerError != null) throw registerError!;
  }

  @override
  Future<void> loginWithPassword({required String email, required String password}) async {
    loginPasswords.add(password);
    if (loginError != null) throw loginError!;
  }

  @override
  Future<AuthUser> verifyOtp({required String email, required String code}) async {
    otpCodes.add(code);
    if (otpError != null) throw otpError!;
    if (code != validCode) throw const AuthException("Ce code n'est pas le bon. Vérifie-le et réessaie.");
    final user = AuthUser(
      id: 'user-1',
      email: email,
      firstName: 'Awa',
      lastName: 'Koffi',
      isVerified: true,
      needsIdentity: false,
    );
    await store.setSession(accessToken: 'jeton', needsIdentity: false, needsProfile: true);
    store.setCurrentUser(user.toProfile());
    return user;
  }

  @override
  Future<void> resendOtp(String email) async => resendCalls++;

  Future<AuthUser> _social() async {
    if (socialError != null) throw socialError!;
    await store.setSession(
      accessToken: 'jeton',
      needsIdentity: socialUser.needsIdentity,
      needsProfile: true,
    );
    store.setCurrentUser(socialUser.toProfile());
    return socialUser;
  }

  @override
  Future<AuthUser> signInWithGoogle() => _social();

  @override
  Future<AuthUser> signInWithFacebook() => _social();

  @override
  Future<AuthUser> saveIdentity({required String firstName, required String lastName}) async {
    saveIdentityCalls++;
    if (identityError != null) throw identityError!;
    final user = AuthUser(
      id: socialUser.id,
      email: socialUser.email,
      firstName: firstName,
      lastName: lastName,
      isVerified: true,
      needsIdentity: false,
    );
    store.setCurrentUser(user.toProfile());
    await store.markIdentityDone();
    return user;
  }

  @override
  Future<CurrentUserProfile?> getCurrentUser() async => store.currentUser.value;

  @override
  Future<void> logout() async {
    logoutCalls++;
    await store.clear();
  }
}

class FakeMailAppLauncher implements MailAppLauncher {
  bool result = true;
  int calls = 0;

  @override
  Future<bool> openMailApp() async {
    calls++;
    return result;
  }
}

class FakeDeepLinkService implements VerificationDeepLinkService {
  void Function(String? code)? _onOtpLink;
  int stopCalls = 0;

  bool get isListening => _onOtpLink != null;

  /// Simule l'ouverture de `loveline://otp`, avec ou sans `?code=`.
  void simulateLink({String? code}) => _onOtpLink?.call(code);

  @override
  void startListening({required void Function(String? code) onOtpLink}) => _onOtpLink = onOtpLink;

  @override
  void stopListening() {
    stopCalls++;
    _onOtpLink = null;
  }
}

/// Doublure du dépôt de profil : note ce qu'on lui envoie, n'appelle aucun serveur.
class FakeProfileRepository implements ProfileRepository {
  final List<Map<String, Object?>> savedProfiles = [];
  final List<MediaKind> uploads = [];
  final List<String> deletions = [];
  int deferCalls = 0;
  int completeCalls = 0;
  ProfileException? failure;
  int _next = 0;

  @override
  Future<void> saveProfile({
    Gender? gender,
    int? age,
    String? filiereId,
    List<String>? interests,
    String? bio,
  }) async {
    if (failure != null) throw failure!;
    savedProfiles.add({
      'gender': gender,
      'age': age,
      'filiere': filiereId,
      'interests': interests,
      'bio': bio,
    });
  }

  @override
  Future<UploadedMedia> upload({
    required MediaKind kind,
    required File file,
    VerificationDocType? docType,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (failure != null) throw failure!;
    uploads.add(kind);
    onProgress?.call(1);
    return UploadedMedia(id: 'media-${_next++}', url: null);
  }

  @override
  Future<void> deleteMedia({required MediaKind kind, required String id}) async => deletions.add(id);

  @override
  Future<void> deferVerification() async => deferCalls++;

  @override
  Future<void> completeProfile() async {
    if (failure != null) throw failure!;
    completeCalls++;
  }
}

class FakeMediaPicker implements MediaPicker {
  File? video;
  List<File> photos = const [];
  Duration? duration = const Duration(seconds: 12);

  @override
  Future<File?> pickVideo({required bool fromCamera}) async => video;

  @override
  Future<List<File>> pickPhotos({required int limit}) async => photos.take(limit).toList();

  @override
  Future<File?> takePhoto() async => photos.isEmpty ? null : photos.first;

  @override
  Future<Duration?> videoDuration(File file) async => duration;

  @override
  Future<String?> videoThumbnail(File file) async => null;
}

/// Profil du fil pour les tests, avec une photo ou une vidéo en tête.
FeedItem feedItem(int id, {bool video = false, String name = 'Awa', bool superLikedYou = false}) {
  return FeedItem(
    impressionId: id * 10,
    requestId: 'req',
    superLikedYou: superLikedYou,
    profile: SwipeProfile(
      id: id,
      firstName: '$name$id',
      age: 20 + id,
      bio: 'Bio de $name$id',
      media: [SwipeMedia(id: id * 100, kind: video ? SwipeMediaKind.video : SwipeMediaKind.photo, url: '')],
    ),
  );
}

/// Doublure du serveur de swipe : sert des pages préparées, note ce qu'on lui envoie.
class FakeSwipeRepository implements SwipeRepository {
  final List<FeedPage> pages = [];
  int fetchCalls = 0;
  SwipeException? fetchError;

  final List<(int, SwipeDecision)> swipes = [];
  SwipeException? swipeError;
  bool matchOnLike = false;

  FeedItem? rewindResult;
  SwipeException? rewindError;
  int rewindCalls = 0;

  DateTime? boostResult;
  SwipeException? boostError;
  int boostCalls = 0;

  Entitlements entitlements = const Entitlements();
  FeedPreferences preferences = const FeedPreferences();
  SwipeException? preferencesError;

  final List<int> blocked = [];
  final List<(int, ReportReason)> reported = [];
  final List<List<Map<String, Object?>>> eventBatches = [];
  SwipeException? eventsError;

  @override
  Future<FeedPage> fetchFeed({int size = 10}) async {
    fetchCalls++;
    if (fetchError != null) throw fetchError!;
    return pages.isEmpty ? const FeedPage(requestId: 'req', items: []) : pages.removeAt(0);
  }

  @override
  Future<SwipeOutcome> swipe({required int impressionId, required SwipeDecision decision, int? dwellMs}) async {
    if (swipeError != null) throw swipeError!;
    swipes.add((impressionId, decision));
    final matched = matchOnLike && decision != SwipeDecision.pass;
    return SwipeOutcome(matched: matched, matchId: matched ? 1 : null);
  }

  @override
  Future<FeedItem> rewind() async {
    rewindCalls++;
    if (rewindError != null) throw rewindError!;
    return rewindResult ?? (throw const SwipeException('Rien à annuler.', code: 'nothing_to_rewind'));
  }

  @override
  Future<DateTime> activateBoost() async {
    boostCalls++;
    if (boostError != null) throw boostError!;
    return boostResult ?? DateTime.now().add(const Duration(minutes: 30));
  }

  @override
  Future<Entitlements> getEntitlements() async => entitlements;

  @override
  Future<FeedPreferences> getPreferences() async => preferences;

  @override
  Future<FeedPreferences> savePreferences(FeedPreferences value) async {
    if (preferencesError != null) throw preferencesError!;
    return preferences = value;
  }

  @override
  Future<void> block(int userId) async => blocked.add(userId);

  @override
  Future<void> report(int userId, ReportReason reason, {String details = ''}) async => reported.add((userId, reason));

  @override
  Future<EventBatchResult> sendEvents(List<Map<String, Object?>> events) async {
    if (eventsError != null) throw eventsError!;
    eventBatches.add(List.of(events));
    return EventBatchResult(accepted: events.length, duplicates: 0, rejected: 0);
  }
}

/// Doublure du cache de médias : ne touche ni au disque ni au réseau.
class FakeMediaCache implements MediaCache {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  void prefetch(String url) {}

  @override
  Future<File?> fileFor(String url) async => null;
}

class TestDependencies {
  TestDependencies({
    required this.preferences,
    required this.secureStorage,
    required this.sessionStore,
    required this.repository,
    required this.mailLauncher,
    required this.deepLinks,
    required this.profileRepository,
    required this.mediaPicker,
    required this.drafts,
    required this.ageSync,
    required this.swipeRepository,
    required this.swipeOutbox,
    required this.tracker,
  });

  final LocalPreferencesService preferences;
  final InMemorySecureStorage secureStorage;
  final AuthSessionStore sessionStore;
  final FakeAuthRepository repository;
  final FakeMailAppLauncher mailLauncher;
  final FakeDeepLinkService deepLinks;
  final FakeProfileRepository profileRepository;
  final FakeMediaPicker mediaPicker;
  final ProfileDraftStore drafts;
  final AgeSyncService ageSync;
  final FakeSwipeRepository swipeRepository;
  final SwipeOutbox swipeOutbox;
  final EventTracker tracker;
}

/// Remplace le conteneur d'injection par des doublures, et le vide à la fin du test.
Future<TestDependencies> setUpTestDependencies({bool seenOnboarding = false}) async {
  await getIt.reset();
  SharedPreferences.setMockInitialValues({if (seenOnboarding) 'has_seen_onboarding': true});
  final prefs = LocalPreferencesService(await SharedPreferences.getInstance());
  final secure = InMemorySecureStorage();
  final store = AuthSessionStore(secure);
  final repository = FakeAuthRepository(store);
  final mail = FakeMailAppLauncher();
  final links = FakeDeepLinkService();
  final profileRepository = FakeProfileRepository();
  final picker = FakeMediaPicker();
  final drafts = ProfileDraftStore(prefs, secure);
  final ageSync = AgeSyncService(drafts, prefs, profileRepository, store);
  final swipeRepository = FakeSwipeRepository();
  final swipeOutbox = SwipeOutbox(prefs);
  final tracker = EventTracker(prefs, swipeRepository);

  getIt
    ..registerSingleton<LocalPreferencesService>(prefs)
    ..registerSingleton<AuthSessionStore>(store)
    ..registerSingleton<AuthRepository>(repository)
    ..registerSingleton<MailAppLauncher>(mail)
    ..registerSingleton<VerificationDeepLinkService>(links)
    ..registerSingleton<ProfileRepository>(profileRepository)
    ..registerSingleton<MediaPicker>(picker)
    ..registerSingleton<ProfileDraftStore>(drafts)
    ..registerSingleton<AgeSyncService>(ageSync)
    ..registerSingleton<SwipeRepository>(swipeRepository)
    ..registerSingleton<SwipeOutbox>(swipeOutbox)
    ..registerSingleton<EventTracker>(tracker)
    ..registerSingleton<MediaCache>(FakeMediaCache());
  addTearDown(getIt.reset);

  return TestDependencies(
    preferences: prefs,
    secureStorage: secure,
    sessionStore: store,
    repository: repository,
    mailLauncher: mail,
    deepLinks: links,
    profileRepository: profileRepository,
    mediaPicker: picker,
    drafts: drafts,
    ageSync: ageSync,
    swipeRepository: swipeRepository,
    swipeOutbox: swipeOutbox,
    tracker: tracker,
  );
}
