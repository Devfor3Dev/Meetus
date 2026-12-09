import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/swipe/data/media_cache.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';
import 'package:loveline/features/swipe/presentation/widgets/profile_sheet.dart';

void main() {
  testWidgets('la fiche plein écran présente photos, identité et actions',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final item = FeedItem(
      impressionId: 7,
      profile: SwipeProfile(
        id: 12,
        firstName: 'Awa',
        age: 24,
        bio: 'Aime les voyages et les longues discussions.',
        filiereName: 'Informatique',
        verified: true,
        isOnline: true,
        badge: const ProfileBadge(
          kind: BadgeKind.verified,
          label: 'Profil vérifié',
        ),
        interests: const [SwipeInterest(id: 'cinema', label: 'Cinéma')],
        media: const [
          SwipeMedia(id: 1, kind: SwipeMediaKind.photo, url: ''),
          SwipeMedia(id: 2, kind: SwipeMediaKind.photo, url: ''),
          SwipeMedia(id: 3, kind: SwipeMediaKind.photo, url: ''),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: ProfileSheet(item: item, cache: MediaCache())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Awa, 24'), findsOneWidget);
    expect(find.text('Authentifié'), findsOneWidget);
    expect(find.text('Informatique'), findsWidgets);
    expect(find.text('Aime les voyages et les longues discussions.'),
        findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('Informations'), findsOneWidget);
    expect(find.text('Cinéma'), findsOneWidget);
    expect(find.text('Salut'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Cadeau'), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
