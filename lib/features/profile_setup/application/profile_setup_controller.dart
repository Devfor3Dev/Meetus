import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/injection.dart';
import '../../../core/storage/auth_session_store.dart';
import '../../../core/storage/local_preferences_service.dart';
import '../data/profile_draft_store.dart';
import '../data/profile_repository.dart';
import '../domain/birth_date_rules.dart';
import '../domain/gender.dart';
import '../domain/interest_catalog.dart';
import '../domain/profile_draft.dart';
import '../domain/profile_exception.dart';
import '../domain/profile_step.dart';
import '../domain/verification_document.dart';

@immutable
class ProfileSetupState {
  const ProfileSetupState({
    this.draft = const ProfileDraft(),
    this.ready = false,
    this.isLoading = false,
    this.errorMessage,
  });

  final ProfileDraft draft;

  /// False tant que le brouillon n'est pas relu sur l'appareil.
  final bool ready;
  final bool isLoading;
  final String? errorMessage;

  ProfileStep get step => draft.step;

  /// Âge calculé à partir de la date de naissance, ou null s'il n'y en a pas encore.
  int? ageOn(DateTime today) {
    final birth = draft.birthDate;
    return birth == null ? null : BirthDateRules.ageOn(birth, today);
  }

  ProfileSetupState copyWith({
    ProfileDraft? draft,
    bool? ready,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ProfileSetupState(
      draft: draft ?? this.draft,
      ready: ready ?? this.ready,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Longueur minimale de la biographie.
const int kBioMinLength = 10;
const int kBioMaxLength = 500;

class ProfileSetupController extends Notifier<ProfileSetupState> {
  ProfileDraftStore get _store => getIt<ProfileDraftStore>();
  ProfileRepository get _repository => getIt<ProfileRepository>();
  AuthSessionStore get _session => getIt<AuthSessionStore>();
  LocalPreferencesService get _prefs => getIt<LocalPreferencesService>();

  /// Horloge remplaçable dans les tests.
  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  @override
  ProfileSetupState build() {
    _load();
    return const ProfileSetupState();
  }

  Future<void> _load() async {
    final draft = await _store.load();
    state = state.copyWith(draft: draft, ready: true);
  }

  Future<void> _update(ProfileDraft draft, {bool persist = true}) async {
    state = state.copyWith(draft: draft, clearError: true);
    if (persist) await _store.save(draft);
  }

  // Réponses

  Future<void> acknowledgeNotice() => _goTo(ProfileStep.gender);

  Future<void> selectGender(Gender gender) => _update(state.draft.copyWith(gender: gender));

  Future<void> setBirthDate(DateTime date) => _update(state.draft.copyWith(birthDate: date));

  Future<void> selectFiliere(String filiereId) =>
      _update(state.draft.copyWith(filiereId: filiereId));

  /// Ajoute ou retire un centre d'intérêt. Au maximum, un ajout est ignoré.
  Future<void> toggleInterest(String id) {
    final current = Set<String>.of(state.draft.interests);
    if (!current.remove(id)) {
      if (current.length >= InterestCatalog.maxSelected) return Future<void>.value();
      current.add(id);
    }
    return _update(state.draft.copyWith(interests: current));
  }

  /// La biographie n'est pas écrite sur l'appareil à chaque lettre : seulement quand on
  /// change d'étape.
  void setBio(String bio) => state = state.copyWith(draft: state.draft.copyWith(bio: bio));

  Future<void> selectDocType(VerificationDocType type) =>
      _update(state.draft.copyWith(docType: type));

  // Navigation

  /// Ce que le brouillon seul permet de contrôler. Les médias et les documents se
  /// contrôlent dans leur propre contrôleur.
  bool canContinue(ProfileStep step) {
    final draft = state.draft;
    return switch (step) {
      ProfileStep.notice => true,
      ProfileStep.gender => draft.gender != null,
      ProfileStep.birthDate => draft.birthDate != null &&
          BirthDateRules.validate(draft.birthDate!, clock()) == null,
      ProfileStep.faculty => draft.filiereId != null,
      ProfileStep.interests => draft.interests.length >= InterestCatalog.minSelected &&
          draft.interests.length <= InterestCatalog.maxSelected,
      ProfileStep.bio => draft.bio.trim().length >= kBioMinLength &&
          draft.bio.trim().length <= kBioMaxLength,
      ProfileStep.videos || ProfileStep.photos || ProfileStep.verification => true,
      ProfileStep.welcome => false,
    };
  }

  Future<void> next() async {
    final target = state.step.next;
    if (target == null || !canContinue(state.step)) return;
    // Entre vérification et bienvenue, c'est submit qui avance : il envoie le profil.
    if (target == ProfileStep.welcome) return;
    await _goTo(target);
  }

  Future<void> back() async {
    final target = state.step.previous;
    if (target == null || state.step == ProfileStep.welcome || state.isLoading) return;
    await _goTo(target);
  }

  Future<void> _goTo(ProfileStep step) {
    return _update(state.draft.copyWith(step: step));
  }

  // Envoi

  /// Dernière étape : envoie les réponses, dit au serveur que le profil est fini, puis
  /// passe à la bienvenue. Avec [deferVerification], le serveur démarre en plus le
  /// compte à rebours de sept jours.
  Future<void> submit({required bool deferVerification}) async {
    if (state.isLoading) return;
    final draft = state.draft;
    final birth = draft.birthDate;
    if (birth == null || draft.gender == null || draft.filiereId == null) {
      state = state.copyWith(errorMessage: 'Il manque des réponses à ton profil. Reviens en arrière.');
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final age = BirthDateRules.ageOn(birth, clock());
      await _repository.saveProfile(
        gender: draft.gender,
        age: age,
        filiereId: draft.filiereId,
        interests: draft.interests.toList(),
        bio: draft.bio.trim(),
      );
      if (deferVerification) await _repository.deferVerification();
      await _repository.completeProfile();
      await _prefs.setLastSyncedAge(age);

      final done = draft.copyWith(step: ProfileStep.welcome, verificationDeferred: deferVerification);
      state = state.copyWith(draft: done, isLoading: false);
      await _store.save(done);
    } on ProfileException catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.publicMessage);
    }
  }

  /// « C'est parti » : le parcours est fini, le routeur envoie vers l'accueil.
  Future<void> enterApp() async {
    await _store.clearDraft();
    await _session.markProfileDone();
  }
}

final profileSetupControllerProvider =
    NotifierProvider<ProfileSetupController, ProfileSetupState>(ProfileSetupController.new);
