/// Règles du code à usage unique (OTP) reçu par e-mail.
abstract final class OtpRules {
  static const int length = 6;

  /// Délai avant de pouvoir redemander un code. Le serveur applique le sien aussi.
  static const Duration resendCooldown = Duration(seconds: 60);

  static final RegExp _exact = RegExp(r'^\d{6}$');
  static final RegExp _inside = RegExp(r'(?<!\d)\d{6}(?!\d)');

  static bool isValid(String code) => _exact.hasMatch(code);

  /// Ne garde que les chiffres, pour un code collé avec des espaces ou un tiret.
  static String digitsOnly(String raw) => raw.replaceAll(RegExp(r'\D'), '');

  /// Cherche un code à six chiffres dans un texte, par exemple le presse-papiers.
  static String? extractFrom(String text) => _inside.firstMatch(text)?.group(0);

  const OtpRules._();
}
