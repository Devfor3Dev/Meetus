import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/profile_setup/domain/profile_draft.dart';
import 'package:loveline/features/profile_setup/domain/profile_exception.dart';

import '../../support/test_di.dart';

Future<TestDependencies> _setUp({
  DateTime? birth,
  bool needsProfile = false,
  int? lastSynced,
}) async {
  final deps = await setUpTestDependencies(seenOnboarding: true);
  await deps.sessionStore.setSession(
    accessToken: 'jeton',
    needsIdentity: false,
    needsProfile: needsProfile,
  );
  if (birth != null) await deps.drafts.save(ProfileDraft(birthDate: birth));
  if (lastSynced != null) await deps.preferences.setLastSyncedAge(lastSynced);
  return deps;
}

void main() {
  final birth = DateTime(2003, 4, 2);

  test('envoie l’âge quand il n’a jamais été synchronisé', () async {
    final deps = await _setUp(birth: birth);

    final sent = await deps.ageSync.syncIfNeeded(now: DateTime(2026, 11, 30));

    expect(sent, isTrue);
    expect(deps.profileRepository.savedProfiles.single['age'], 23);
    expect(deps.preferences.lastSyncedAge, 23);
  });

  test('n’envoie rien tant que l’âge n’a pas changé', () async {
    final deps = await _setUp(birth: birth, lastSynced: 23);

    final sent = await deps.ageSync.syncIfNeeded(now: DateTime(2026, 12, 31));

    expect(sent, isFalse);
    expect(deps.profileRepository.savedProfiles, isEmpty);
  });

  test('envoie le nouvel âge le jour de l’anniversaire', () async {
    final deps = await _setUp(birth: birth, lastSynced: 23);

    await deps.ageSync.syncIfNeeded(now: DateTime(2027, 4, 1));
    expect(deps.profileRepository.savedProfiles, isEmpty);

    final sent = await deps.ageSync.syncIfNeeded(now: DateTime(2027, 4, 2));
    expect(sent, isTrue);
    expect(deps.profileRepository.savedProfiles.single['age'], 24);
    expect(deps.preferences.lastSyncedAge, 24);
  });

  test('rattrape plusieurs anniversaires manqués en un seul envoi', () async {
    final deps = await _setUp(birth: birth, lastSynced: 23);

    await deps.ageSync.syncIfNeeded(now: DateTime(2029, 6, 1));

    expect(deps.profileRepository.savedProfiles.single['age'], 26);
  });

  test('si le serveur est injoignable, on réessaiera et l’âge gardé ne change pas', () async {
    final deps = await _setUp(birth: birth, lastSynced: 23);
    deps.profileRepository.failure = ProfileException.network();

    final sent = await deps.ageSync.syncIfNeeded(now: DateTime(2027, 4, 2));

    expect(sent, isFalse);
    expect(deps.preferences.lastSyncedAge, 23);

    deps.profileRepository.failure = null;
    expect(await deps.ageSync.syncIfNeeded(now: DateTime(2027, 4, 3)), isTrue);
  });

  test('ne fait rien pendant la création du profil', () async {
    final deps = await _setUp(birth: birth, needsProfile: true);

    expect(await deps.ageSync.syncIfNeeded(now: DateTime(2026, 11, 30)), isFalse);
    expect(deps.profileRepository.savedProfiles, isEmpty);
  });

  test('ne fait rien sans session', () async {
    final deps = await setUpTestDependencies(seenOnboarding: true);
    await deps.drafts.save(ProfileDraft(birthDate: birth));

    expect(await deps.ageSync.syncIfNeeded(now: DateTime(2026, 11, 30)), isFalse);
  });

  test('ne fait rien sans date de naissance sur l’appareil', () async {
    final deps = await _setUp();

    expect(await deps.ageSync.syncIfNeeded(now: DateTime(2026, 11, 30)), isFalse);
    expect(deps.profileRepository.savedProfiles, isEmpty);
  });
}
