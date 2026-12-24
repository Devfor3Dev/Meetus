import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:injectable/injectable.dart';

import '../domain/otp_rules.dart';

/// Écoute le lien `loveline://otp`, ouvert par la page que l'API sert quand on touche
/// le bouton « Ouvrir Loveline » dans l'e-mail du code. Il ramène dans l'application,
/// sur l'écran du code. S'il porte `?code=123456`, le code est repris tel quel, sinon
/// la personne le copie depuis l'e-mail et le colle.
///
/// Le manifeste Android et le Info.plist iOS doivent déclarer ce schéma : c'est fait
/// dans `AndroidManifest.xml` (intent-filter) et `Info.plist` (CFBundleURLTypes).
@lazySingleton
class VerificationDeepLinkService {
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _subscription;

  /// [onOtpLink] reçoit le code s'il figurait dans le lien et qu'il est valide.
  void startListening({required void Function(String? code) onOtpLink}) {
    _subscription?.cancel();
    _subscription = _appLinks.uriLinkStream.listen((uri) {
      if (uri.scheme != 'loveline' || uri.host != 'otp') return;
      final code = uri.queryParameters['code'];
      onOtpLink(code != null && OtpRules.isValid(code) ? code : null);
    });
  }

  void stopListening() {
    _subscription?.cancel();
    _subscription = null;
  }
}
