import 'dart:math' as math;

/// Raison pour laquelle une date de naissance est refusée.
enum BirthDateIssue { inFuture, tooYoung, tooOld }

/// Règles de la date de naissance. L'application garde la date sur l'appareil et n'envoie
/// au serveur que l'âge, qu'elle recalcule : voir `AgeSyncService`.
abstract final class BirthDateRules {
  static const int minAge = 18;
  static const int maxAge = 60;

  /// Âge révolu à la date [today]. L'anniversaire compte le jour même.
  static int ageOn(DateTime birth, DateTime today) {
    var age = today.year - birth.year;
    final hadBirthday =
        today.month > birth.month || (today.month == birth.month && today.day >= birth.day);
    if (!hadBirthday) age--;
    return age;
  }

  static int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  /// Construit une date en ramenant le jour au dernier jour du mois si besoin
  /// (31 février devient 28 ou 29 février).
  static DateTime clamped(int year, int month, int day) {
    return DateTime(year, month, math.min(day, daysInMonth(year, month)));
  }

  static BirthDateIssue? validate(DateTime birth, DateTime today) {
    if (birth.isAfter(today)) return BirthDateIssue.inFuture;
    final age = ageOn(birth, today);
    if (age < minAge) return BirthDateIssue.tooYoung;
    if (age > maxAge) return BirthDateIssue.tooOld;
    return null;
  }

  static String messageFor(BirthDateIssue issue) {
    return switch (issue) {
      BirthDateIssue.inFuture => 'Cette date n’est pas encore passée.',
      BirthDateIssue.tooYoung => 'Tu dois avoir au moins $minAge ans pour utiliser Loveline.',
      BirthDateIssue.tooOld => 'Vérifie ton année de naissance.',
    };
  }

  /// Année par défaut proposée par la roue : 21 ans, un âge d'étudiant.
  static DateTime suggestion(DateTime today) => DateTime(today.year - 21, 1, 1);

  static const List<String> monthNames = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];

  const BirthDateRules._();
}
