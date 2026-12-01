import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/profile_setup/domain/gender.dart';
import 'package:loveline/features/profile_setup/domain/media_rules.dart';
import 'package:loveline/features/profile_setup/domain/profile_draft.dart';
import 'package:loveline/features/profile_setup/domain/profile_step.dart';
import 'package:loveline/features/profile_setup/domain/verification_document.dart';

void main() {
  test('un brouillon survit à l’écriture puis à la lecture', () {
    final draft = const ProfileDraft(
      step: ProfileStep.interests,
      gender: Gender.female,
      filiereId: 'fast-physique',
      interests: const {'foot-barca', 'plat-pate'},
      bio: 'Salut',
      docType: VerificationDocType.studentCard,
      verificationDeferred: true,
    );

    final back = ProfileDraft.fromJson(draft.toJson(), birthDate: DateTime(2003, 4, 2));

    expect(back.step, ProfileStep.interests);
    expect(back.gender, Gender.female);
    expect(back.filiereId, 'fast-physique');
    expect(back.interests, {'foot-barca', 'plat-pate'});
    expect(back.bio, 'Salut');
    expect(back.docType, VerificationDocType.studentCard);
    expect(back.verificationDeferred, isTrue);
    expect(back.birthDate, DateTime(2003, 4, 2));
  });

  test('la date de naissance n’est pas dans le JSON', () {
    final json = ProfileDraft(birthDate: DateTime(2003, 4, 2)).toJson();
    expect(json, isNot(contains('2003')));
  });

  test('un JSON abîmé donne un brouillon vide au lieu de planter', () {
    expect(ProfileDraft.fromJson('{pas du json').step, ProfileStep.notice);
    expect(ProfileDraft.fromJson('[1,2]').step, ProfileStep.notice);
    expect(ProfileDraft.fromJson(null).step, ProfileStep.notice);
    expect(ProfileDraft.fromJson('').interests, isEmpty);
  });

  test('une étape inconnue revient à l’avertissement', () {
    expect(ProfileDraft.fromJson('{"step":"supprimee"}').step, ProfileStep.notice);
  });

  test('un fichier retenu garde son identifiant et son type', () {
    const media = StoredMedia(serverId: 'm1', kind: MediaKind.video, path: '/a.mp4', thumbPath: '/t.jpg');
    final back = StoredMedia.fromMap(media.toMap());
    expect(back?.serverId, 'm1');
    expect(back?.kind, MediaKind.video);
    expect(back?.thumbPath, '/t.jpg');
    expect(StoredMedia.fromMap({'id': 1}), isNull);
    expect(StoredMedia.fromMap('x'), isNull);
  });

  group('étapes', () {
    test('la barre compte huit étapes, sans l’avertissement ni la bienvenue', () {
      expect(ProfileStep.counted, hasLength(8));
      expect(ProfileStep.notice.progressIndex, isNull);
      expect(ProfileStep.welcome.progressIndex, isNull);
      expect(ProfileStep.gender.progressIndex, 0);
      expect(ProfileStep.verification.progressIndex, 7);
    });

    test('la lueur avance de 0 à 1 sur tout le parcours', () {
      expect(ProfileStep.notice.glowProgress, 0);
      expect(ProfileStep.welcome.glowProgress, 1);
      final values = ProfileStep.values.map((s) => s.glowProgress).toList();
      expect(values, orderedEquals([...values]..sort()));
    });

    test('previous et next bornent le parcours', () {
      expect(ProfileStep.notice.previous, isNull);
      expect(ProfileStep.welcome.next, isNull);
      expect(ProfileStep.gender.previous, ProfileStep.notice);
      expect(ProfileStep.verification.next, ProfileStep.welcome);
    });
  });
}
