import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/injection.dart';
import '../../../core/storage/auth_session_store.dart';
import '../data/auth_repository.dart';
import '../data/mail_app_launcher.dart';
import '../data/verification_deep_link_service.dart';
import '../domain/auth_exception.dart';
import '../domain/auth_user.dart';
import '../domain/otp_rules.dart';
import '../domain/person_name.dart';
import '../domain/signup_rules.dart';

/// Étapes du flux d'authentification.
///
/// Inscription : e-mail, confirmation, identité (prénom et nom), mot de passe, code.
/// Connexion : e-mail, confirmation, mot de passe, code.
/// Une fois le code bon, la session est ouverte et c'est le routeur qui envoie la
/// personne vers la création du profil ou vers l'accueil.
enum AuthStep {
  emailEntry,
  confirmEmail,

  /// Compte déjà inscrit et vérifié.
  loginPassword,

  /// Inscription, première étape. Aussi utilisée après une connexion Google ou
  /// Facebook quand le prénom et le nom manquent.
  identity,

  /// Inscription, seconde étape.
  createPassword,

  /// Code à usage unique reçu par e-mail, pour l'inscription comme pour la connexion.
  otp,
}

class AuthFlowState {
  const AuthFlowState({
    required this.step,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.isLoading,
    this.socialIdentity = false,
    this.resendSeconds = 0,
    this.suggestedCode,
    this.errorMessage,
    this.infoMessage,
  });

  factory AuthFlowState.initial() => const AuthFlowState(
        step: AuthStep.emailEntry,
        email: '',
        firstName: '',
        lastName: '',
        isLoading: false,
      );

  final AuthStep step;
  final String email;
  final String firstName;
  final String lastName;
  final bool isLoading;

  /// True quand l'étape d'identité suit une connexion Google ou Facebook : le
  /// compte existe déjà, il ne faut ni mot de passe ni code.
  final bool socialIdentity;

  /// Secondes restantes avant de pouvoir redemander un code. Zéro : c'est possible.
  final int resendSeconds;

  /// Code reçu par le lien `loveline://otp?code=...`, à reprendre dans le champ.
  final String? suggestedCode;

  final String? errorMessage;

  /// Confirmation neutre, distincte de [errorMessage] pour ne pas afficher une
  /// erreur sur une action qui a réussi.
  final String? infoMessage;

  AuthFlowState copyWith({
    AuthStep? step,
    String? email,
    String? firstName,
    String? lastName,
    bool? isLoading,
    bool? socialIdentity,
    int? resendSeconds,
    String? suggestedCode,
    String? errorMessage,
    String? infoMessage,
    bool clearError = false,
    bool clearInfo = false,
    bool clearSuggestedCode = false,
  }) {
    return AuthFlowState(
      step: step ?? this.step,
      email: email ?? this.email,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      isLoading: isLoading ?? this.isLoading,
      socialIdentity: socialIdentity ?? this.socialIdentity,
      resendSeconds: resendSeconds ?? this.resendSeconds,
      suggestedCode: clearSuggestedCode ? null : (suggestedCode ?? this.suggestedCode),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      infoMessage: clearInfo ? null : (infoMessage ?? this.infoMessage),
    );
  }
}

class AuthFlowController extends Notifier<AuthFlowState> {
  AuthRepository get _repository => getIt<AuthRepository>();
  VerificationDeepLinkService get _deepLinkService => getIt<VerificationDeepLinkService>();
  MailAppLauncher get _mailLauncher => getIt<MailAppLauncher>();
  AuthSessionStore get _session => getIt<AuthSessionStore>();

  bool _isExistingUser = false;
  bool _isExistingVerified = false;

  /// True quand le code suit un mot de passe : « Retour » revient alors au mot de
  /// passe plutôt qu'à l'adresse.
  bool _otpFromLogin = false;

  Timer? _resendTimer;

  /// Service d'écoute du lien, gardé tant qu'il écoute pour pouvoir l'arrêter à la fermeture.
  VerificationDeepLinkService? _listeningService;

  int _failedLoginAttempts = 0;
  DateTime? _loginLockedUntil;

  static const int _maxLocalLoginAttempts = 5;
  static const Duration _localLockoutDuration = Duration(minutes: 2);

  @override
  AuthFlowState build() {
    // Après une déconnexion, le flux repart de zéro.
    // Les dépendances sont lues une fois : à la fermeture, le conteneur d'injection peut
    // déjà être vidé (tests), on ne doit plus rien lui demander.
    final session = _session;
    void resetOnSignOut() {
      if (!session.isAuthenticated.value) {
        _stopOtpWatchers();
        state = AuthFlowState.initial();
      }
    }

    session.isAuthenticated.addListener(resetOnSignOut);
    ref.onDispose(() {
      session.isAuthenticated.removeListener(resetOnSignOut);
      _stopOtpWatchers();
    });

    // Une session ouverte sans prénom ni nom (application fermée en plein flux)
    // reprend directement à la saisie de l'identité.
    if (_session.isAuthenticated.value && _session.needsIdentity.value) {
      return AuthFlowState.initial().copyWith(
        step: AuthStep.identity,
        socialIdentity: true,
        email: _session.currentUser.value?.email ?? '',
      );
    }
    return AuthFlowState.initial();
  }

  Future<void> submitEmail(String email) async {
    final normalized = SignupRules.normalizeEmail(email);
    if (!SignupRules.isValidEmail(normalized)) {
      state = state.copyWith(errorMessage: 'Entre une adresse e-mail valide.');
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true, clearInfo: true);
    try {
      final result = await _repository.checkEmailExists(normalized);
      _isExistingUser = result.exists;
      _isExistingVerified = result.isVerified;
      state = state.copyWith(email: normalized, step: AuthStep.confirmEmail, isLoading: false);
    } on AuthException catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.publicMessage);
    }
  }

  /// Un nouveau compte passe à la saisie de l'identité, un compte vérifié passe au
  /// mot de passe, un compte existant mais pas vérifié reçoit un code tout de suite :
  /// le code prouve l'adresse, il n'y a pas de mot de passe à redemander.
  Future<void> confirmEmailAndProceed() async {
    if (!_isExistingUser) {
      state = state.copyWith(step: AuthStep.identity, socialIdentity: false, clearError: true);
      return;
    }
    if (_isExistingVerified) {
      state = state.copyWith(step: AuthStep.loginPassword, clearError: true);
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repository.resendOtp(state.email);
      _otpFromLogin = false;
      _enterOtpStep();
    } on AuthException catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.publicMessage);
    }
  }

  void editEmail() {
    _stopOtpWatchers();
    state = state.copyWith(
      step: AuthStep.emailEntry,
      clearError: true,
      clearInfo: true,
      clearSuggestedCode: true,
      resendSeconds: 0,
    );
  }

  /// Retour d'une étape, d'après le même ordre que l'avance.
  void back() {
    switch (state.step) {
      case AuthStep.confirmEmail:
        editEmail();
      case AuthStep.loginPassword:
        state = state.copyWith(step: AuthStep.confirmEmail, clearError: true);
      case AuthStep.identity:
        if (state.socialIdentity) return;
        state = state.copyWith(step: AuthStep.confirmEmail, clearError: true);
      case AuthStep.createPassword:
        state = state.copyWith(step: AuthStep.identity, clearError: true);
      case AuthStep.otp:
        if (_otpFromLogin) {
          _stopOtpWatchers();
          state = state.copyWith(
            step: AuthStep.loginPassword,
            clearError: true,
            clearInfo: true,
            clearSuggestedCode: true,
            resendSeconds: 0,
          );
        } else {
          editEmail();
        }
      case AuthStep.emailEntry:
        return;
    }
  }

  Future<void> submitIdentity({required String firstName, required String lastName}) async {
    final first = PersonName.normalize(firstName);
    final last = PersonName.normalize(lastName);
    if (PersonName.validate(first) != null || PersonName.validate(last) != null) {
      state = state.copyWith(errorMessage: 'Vérifie ton prénom et ton nom.');
      return;
    }

    if (!state.socialIdentity) {
      state = state.copyWith(
        firstName: first,
        lastName: last,
        step: AuthStep.createPassword,
        clearError: true,
      );
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repository.saveIdentity(firstName: first, lastName: last);
      // Le routeur prend le relais : identité enregistrée, il envoie vers le profil.
      state = state.copyWith(firstName: first, lastName: last, isLoading: false);
    } on AuthException catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.publicMessage);
    }
  }

  /// Connexion, première moitié : le mot de passe est bon, un code part par e-mail.
  Future<void> submitLoginPassword(String password) async {
    final lockedUntil = _loginLockedUntil;
    if (lockedUntil != null) {
      if (DateTime.now().isBefore(lockedUntil)) {
        final remaining = lockedUntil.difference(DateTime.now()).inSeconds;
        state = state.copyWith(errorMessage: 'Trop de tentatives. Réessaie dans $remaining s.');
        return;
      }
      _loginLockedUntil = null;
      _failedLoginAttempts = 0;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repository.loginWithPassword(email: state.email, password: password);
      _failedLoginAttempts = 0;
      _otpFromLogin = true;
      _enterOtpStep();
    } on AuthException catch (error) {
      _failedLoginAttempts++;
      if (_failedLoginAttempts >= _maxLocalLoginAttempts) {
        _loginLockedUntil = DateTime.now().add(_localLockoutDuration);
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'Trop de tentatives. Réessaie dans ${_localLockoutDuration.inMinutes} minutes.',
        );
        return;
      }
      state = state.copyWith(isLoading: false, errorMessage: error.publicMessage);
    }
  }

  /// Inscription : le compte est créé, un code part par e-mail.
  Future<void> submitSignupPassword(String password) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repository.register(
        email: state.email,
        firstName: state.firstName,
        lastName: state.lastName,
        password: password,
      );
      _otpFromLogin = false;
      _enterOtpStep();
    } on AuthException catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.publicMessage);
    }
  }

  /// Contrôle le code. S'il est bon la session s'ouvre, et le routeur change d'écran.
  Future<void> submitOtp(String code) async {
    if (state.isLoading) return;
    final digits = OtpRules.digitsOnly(code);
    if (!OtpRules.isValid(digits)) {
      state = state.copyWith(errorMessage: 'Le code compte ${OtpRules.length} chiffres.');
      return;
    }

    state = state.copyWith(
      isLoading: true,
      clearError: true,
      clearInfo: true,
      clearSuggestedCode: true,
    );
    try {
      final user = await _repository.verifyOtp(email: state.email, code: digits);
      _stopOtpWatchers();
      state = state.copyWith(
        isLoading: false,
        firstName: user.firstName ?? state.firstName,
        resendSeconds: 0,
      );
    } on AuthException catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.publicMessage);
    }
  }

  /// Bouton « Renvoyer le code », disponible quand le compte à rebours est fini.
  Future<void> resendOtp() async {
    if (state.isLoading || state.resendSeconds > 0) return;
    state = state.copyWith(isLoading: true, clearError: true, clearInfo: true);
    try {
      await _repository.resendOtp(state.email);
      state = state.copyWith(isLoading: false, infoMessage: 'Un nouveau code vient de partir.');
      _startResendCountdown();
    } on AuthException catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.publicMessage);
    }
  }

  /// L'écran a repris le code suggéré : on l'oublie pour ne pas le rejouer.
  void consumeSuggestedCode() => state = state.copyWith(clearSuggestedCode: true);

  Future<bool> openMailApp() => _mailLauncher.openMailApp();

  Future<void> signInWithGoogle() => _signInWithProvider(_repository.signInWithGoogle);

  Future<void> signInWithFacebook() => _signInWithProvider(_repository.signInWithFacebook);

  /// Depuis l'étape d'identité d'une connexion Google ou Facebook : repartir avec
  /// un autre compte.
  Future<void> switchAccount() async {
    await _repository.logout();
    state = AuthFlowState.initial();
  }

  Future<void> _signInWithProvider(Future<AuthUser> Function() signIn) async {
    if (state.isLoading) return;
    state = state.copyWith(isLoading: true, clearError: true, clearInfo: true);
    try {
      final user = await signIn();
      state = state.copyWith(
        isLoading: false,
        email: user.email,
        firstName: user.firstName ?? '',
        lastName: user.lastName ?? '',
        socialIdentity: user.needsIdentity,
        step: user.needsIdentity ? AuthStep.identity : state.step,
      );
    } on AuthException catch (error) {
      // Fermer la fenêtre du fournisseur n'est pas une erreur à afficher.
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.isCancelled ? null : error.publicMessage,
        clearError: error.isCancelled,
      );
    } catch (error) {
      debugPrint('Erreur pendant la connexion sociale : $error');
      state = state.copyWith(
        isLoading: false,
        errorMessage: AuthException.generic().publicMessage,
      );
    }
  }

  void _enterOtpStep() {
    _listeningService = _deepLinkService..startListening(onOtpLink: _handleOtpLink);
    state = state.copyWith(
      step: AuthStep.otp,
      isLoading: false,
      clearError: true,
      clearInfo: true,
    );
    _startResendCountdown();
  }

  /// Retour par le lien de l'e-mail : l'écran du code est déjà là. S'il y a un code
  /// dans le lien, on le propose au champ.
  void _handleOtpLink(String? code) {
    if (state.step != AuthStep.otp) return;
    if (code != null) state = state.copyWith(suggestedCode: code);
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    state = state.copyWith(resendSeconds: OtpRules.resendCooldown.inSeconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final next = state.resendSeconds - 1;
      if (next <= 0) {
        timer.cancel();
        state = state.copyWith(resendSeconds: 0);
        return;
      }
      state = state.copyWith(resendSeconds: next);
    });
  }

  void _stopOtpWatchers() {
    _resendTimer?.cancel();
    _resendTimer = null;
    _listeningService?.stopListening();
    _listeningService = null;
  }
}

final authFlowControllerProvider =
    NotifierProvider<AuthFlowController, AuthFlowState>(AuthFlowController.new);
