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

    final item = _sampleItem();

    await tester.pumpWidget(
      MaterialApp(home: ProfileSheet(item: item, cache: MediaCache())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Awa, 24'), findsOneWidget);
    expect(find.text('Authentifié'), findsNWidgets(2));
    expect(find.text('Informatique'), findsWidgets);
    expect(find.text('Aime les voyages et les longues discussions.'),
        findsOneWidget);
    expect(find.text('Photo'), findsOneWidget);
    expect(find.text('Information'), findsOneWidget);
    expect(find.text('Cinéma'), findsOneWidget);
    expect(find.text('Salut'), findsOneWidget);
    expect(find.byIcon(Icons.chat_bubble_rounded), findsOneWidget);
    expect(find.byIcon(Icons.card_giftcard_rounded), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Cadeau'), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le bouton Salut ferme la fiche avec le résultat J’aime',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    ProfileSheetResult? result;
    final item = _sampleItem();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await showProfileSheet(
                    context,
                    item: item,
                    cache: MediaCache(),
                  );
                },
                child: const Text('Ouvrir la fiche'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Ouvrir la fiche'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salut'));
    await tester.pumpAndSettle();

    expect(result, ProfileSheetResult.like);
    expect(tester.takeException(), isNull);
  });
}

FeedItem _sampleItem() => const FeedItem(
      impressionId: 7,
      profile: SwipeProfile(
        id: 12,
        firstName: 'Awa',
        age: 24,
        bio: 'Aime les voyages et les longues discussions.',
        filiereName: 'Informatique',
        verified: true,
        isOnline: true,
        badge: ProfileBadge(
          kind: BadgeKind.verified,
          label: 'Profil vérifié',
        ),
        interests: [SwipeInterest(id: 'cinema', label: 'Cinéma')],
        media: [
          SwipeMedia(id: 1, kind: SwipeMediaKind.photo, url: ''),
          SwipeMedia(id: 2, kind: SwipeMediaKind.photo, url: ''),
          SwipeMedia(id: 3, kind: SwipeMediaKind.photo, url: ''),
        ],
      ),
    );
