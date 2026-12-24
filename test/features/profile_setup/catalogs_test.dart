import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/profile_setup/domain/faculty_catalog.dart';
import 'package:loveline/features/profile_setup/domain/interest_catalog.dart';

void main() {
  group('facultés', () {
    test('chaque faculté a au moins une filière', () {
      for (final faculty in FacultyCatalog.all) {
        expect(faculty.filieres, isNotEmpty, reason: faculty.id);
      }
    });

    test('les identifiants de facultés et de filières sont uniques', () {
      final faculties = FacultyCatalog.all.map((f) => f.id).toList();
      expect(faculties.toSet(), hasLength(faculties.length));

      final filieres = [
        for (final faculty in FacultyCatalog.all) ...faculty.filieres.map((f) => f.id),
      ];
      expect(filieres.toSet(), hasLength(filieres.length));
    });

    test('un identifiant de filière commence par celui de sa faculté', () {
      for (final faculty in FacultyCatalog.all) {
        for (final filiere in faculty.filieres) {
          expect(filiere.id, startsWith('${faculty.id}-'));
        }
      }
    });

    test('les identifiants sont utilisables comme nom de fichier de logo', () {
      final valid = RegExp(r'^[a-z0-9-]+$');
      for (final faculty in FacultyCatalog.all) {
        expect(valid.hasMatch(faculty.id), isTrue, reason: faculty.id);
      }
    });

    test('retrouve la faculté et la filière d’un identifiant', () {
      final filiere = FacultyCatalog.all.first.filieres.first;
      expect(FacultyCatalog.filiereById(filiere.id)?.name, filiere.name);
      expect(FacultyCatalog.facultyOfFiliere(filiere.id)?.id, FacultyCatalog.all.first.id);
      expect(FacultyCatalog.filiereById('inconnue'), isNull);
      expect(FacultyCatalog.facultyOfFiliere('inconnue'), isNull);
    });
  });

  group('centres d’intérêt', () {
    test('tous les identifiants sont uniques, duels compris', () {
      final ids = InterestCatalog.allIds.toList();
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('aucun libellé n’est vide ni répété', () {
      final labels = <String>[
        for (final duel in InterestCatalog.duels) ...[duel.a.label, duel.b.label],
        for (final group in InterestCatalog.groups) ...group.interests.map((i) => i.label),
      ];
      expect(labels.every((l) => l.trim().isNotEmpty), isTrue);
      expect(labels.toSet(), hasLength(labels.length));
    });

    test('aucun cliché générique n’est proposé', () {
      const banned = {'lecture', 'écriture', 'danse', 'voyage', 'voyages', 'musique', 'sport'};
      final labels = <String>[
        for (final duel in InterestCatalog.duels) ...[duel.a.label, duel.b.label],
        for (final group in InterestCatalog.groups) ...group.interests.map((i) => i.label),
      ];
      for (final label in labels) {
        expect(banned.contains(label.toLowerCase()), isFalse, reason: label);
      }
    });

    test('le choix est possible : il y a plus de propositions que le maximum', () {
      expect(InterestCatalog.allIds.length, greaterThan(InterestCatalog.maxSelected * 3));
      expect(InterestCatalog.minSelected, lessThan(InterestCatalog.maxSelected));
    });

    test('isKnown reconnaît les identifiants du catalogue', () {
      expect(InterestCatalog.isKnown(InterestCatalog.duels.first.a.id), isTrue);
      expect(InterestCatalog.isKnown('nimporte-quoi'), isFalse);
    });

    test('le football se choisit entre Barça et Real', () {
      final foot = InterestCatalog.duels.firstWhere((d) => d.id == 'duel-foot');
      expect(foot.a.label, contains('Barça'));
      expect(foot.b.label, contains('Real'));
    });
  });
}
