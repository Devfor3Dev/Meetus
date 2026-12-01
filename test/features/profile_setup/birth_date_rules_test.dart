import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/profile_setup/domain/birth_date_rules.dart';

void main() {
  group('ageOn', () {
    test('l’âge augmente le jour de l’anniversaire, pas avant', () {
      final birth = DateTime(2000, 6, 15);
      expect(BirthDateRules.ageOn(birth, DateTime(2026, 6, 14)), 25);
      expect(BirthDateRules.ageOn(birth, DateTime(2026, 6, 15)), 26);
      expect(BirthDateRules.ageOn(birth, DateTime(2026, 6, 16)), 26);
    });

    test('un mois plus tard dans l’année, l’âge est déjà passé', () {
      expect(BirthDateRules.ageOn(DateTime(2000, 1, 1), DateTime(2026, 12, 31)), 26);
      expect(BirthDateRules.ageOn(DateTime(2000, 12, 31), DateTime(2026, 1, 1)), 25);
    });

    test('un 29 février prend son anniversaire le 1er mars les années non bissextiles', () {
      final birth = DateTime(2004, 2, 29);
      expect(BirthDateRules.ageOn(birth, DateTime(2026, 2, 28)), 21);
      expect(BirthDateRules.ageOn(birth, DateTime(2026, 3, 1)), 22);
    });
  });

  group('validate', () {
    final today = DateTime(2026, 11, 30);

    test('accepte un adulte', () {
      expect(BirthDateRules.validate(DateTime(2003, 4, 2), today), isNull);
    });

    test('refuse un mineur, le jour même de ses 18 ans compris la veille', () {
      expect(BirthDateRules.validate(DateTime(2008, 12, 1), today), BirthDateIssue.tooYoung);
      expect(BirthDateRules.validate(DateTime(2008, 11, 30), today), isNull);
    });

    test('refuse une date future', () {
      expect(BirthDateRules.validate(DateTime(2027, 1, 1), today), BirthDateIssue.inFuture);
    });

    test('refuse un âge improbable', () {
      expect(BirthDateRules.validate(DateTime(1950, 1, 1), today), BirthDateIssue.tooOld);
    });

    test('chaque refus a un message', () {
      for (final issue in BirthDateIssue.values) {
        expect(BirthDateRules.messageFor(issue), isNotEmpty);
      }
    });
  });

  group('clamped', () {
    test('ramène le 31 février au dernier jour du mois', () {
      expect(BirthDateRules.clamped(2025, 2, 31), DateTime(2025, 2, 28));
      expect(BirthDateRules.clamped(2024, 2, 31), DateTime(2024, 2, 29));
      expect(BirthDateRules.clamped(2025, 4, 31), DateTime(2025, 4, 30));
    });

    test('laisse un jour valide intact', () {
      expect(BirthDateRules.clamped(2025, 5, 31), DateTime(2025, 5, 31));
    });
  });

  test('la suggestion de départ est majeure', () {
    final today = DateTime(2026, 11, 30);
    expect(BirthDateRules.validate(BirthDateRules.suggestion(today), today), isNull);
  });

  test('les douze mois sont nommés', () {
    expect(BirthDateRules.monthNames, hasLength(12));
  });
}
