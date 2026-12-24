import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/auth/domain/otp_rules.dart';

void main() {
  test('un code valide compte exactement six chiffres', () {
    expect(OtpRules.isValid('123456'), isTrue);
    expect(OtpRules.isValid('12345'), isFalse);
    expect(OtpRules.isValid('1234567'), isFalse);
    expect(OtpRules.isValid('12a456'), isFalse);
    expect(OtpRules.isValid(''), isFalse);
  });

  test('digitsOnly retire espaces et tirets', () {
    expect(OtpRules.digitsOnly('123 456'), '123456');
    expect(OtpRules.digitsOnly('123-456'), '123456');
  });

  test('extractFrom trouve un code isolé dans un texte', () {
    expect(OtpRules.extractFrom('Ton code Loveline : 482913. Il expire.'), '482913');
    expect(OtpRules.extractFrom('rien ici'), isNull);
  });

  test('extractFrom ignore un nombre plus long que le code', () {
    expect(OtpRules.extractFrom('Commande 12345678'), isNull);
  });
}
