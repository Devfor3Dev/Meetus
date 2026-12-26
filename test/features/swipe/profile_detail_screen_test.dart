import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/constants/app_assets.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';
import 'package:loveline/features/swipe/presentation/widgets/profile_sheet.dart';
import 'package:loveline/features/swipe/presentation/widgets/video_pool.dart';

import '../../support/test_di.dart';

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
        badge: ProfileBadge(kind: BadgeKind.verified, label: 'Profil vérifié'),
        interests: [SwipeInterest(id: 'cinema', label: 'Cinéma')],
        media: [
          SwipeMedia(id: 1, kind: SwipeMediaKind.photo, url: ''),
          SwipeMedia(id: 2, kind: SwipeMediaKind.photo, url: ''),
          SwipeMedia(id: 3, kind: SwipeMediaKind.photo, url: ''),
        ],
      ),
    );

Widget _sheet({VideoPool? pool}) {
  final cache = FakeMediaCache();
  return MaterialApp(
    home: ProfileSheet(item: _sampleItem(), cache: cache, pool: pool ?? VideoPool(cache: cache)),
  );
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('la fiche reprend la maquette : prénom et âge, panneau d\'infos, trois boutons', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_sheet());
    await tester.pumpAndSettle();

    expect(find.text('Awa 24'), findsOneWidget); // pas de virgule, comme sur la maquette
    expect(find.text('Filière'), findsOneWidget);
    expect(find.text('Informatique'), findsOneWidget);
    expect(find.text('L’essentiel'), findsOneWidget);
    expect(find.text('24 ans'), findsOneWidget);
    expect(find.text('Profil vérifié'), findsOneWidget);
    expect(find.text('À propos'), findsOneWidget);
    expect(find.text('Aime les voyages et les longues discussions.'), findsOneWidget);
    expect(find.text('Cinéma'), findsOneWidget);
    for (final asset in [
      AppAssets.swipePassButton,
      AppAssets.swipeLikeButton,
      AppAssets.swipeSuperButton,
    ]) {
      expect(find.byKey(ValueKey<String>('sheet-action-$asset')), findsOneWidget);
    }
    expect(find.byType(PageView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('les photos sont alignées à l\'horizontale : on glisse ou on touche le bord droit',
      (tester) async {
    _phone(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_sheet());
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Photo 1 sur 3'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Photo 2 sur 3'), findsOneWidget);

    await tester.tapAt(const Offset(370, 300)); // bord droit de la photo
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Photo 3 sur 3'), findsOneWidget);

    await tester.tapAt(const Offset(20, 300)); // bord gauche
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Photo 2 sur 3'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('chaque bouton rond ferme la fiche avec son résultat', (tester) async {
    _phone(tester);
    for (final (asset, expected) in [
      (AppAssets.swipeLikeButton, ProfileSheetResult.like),
      (AppAssets.swipePassButton, ProfileSheetResult.pass),
      (AppAssets.swipeSuperButton, ProfileSheetResult.superLike),
    ]) {
      ProfileSheetResult? result;
      final cache = FakeMediaCache();
      final pool = VideoPool(cache: cache);
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async =>
                    result = await showProfileSheet(context, item: _sampleItem(), cache: cache, pool: pool),
                child: const Text('Ouvrir la fiche'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Ouvrir la fiche'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey<String>('sheet-action-$asset')));
      await tester.pumpAndSettle();

      expect(result, expected, reason: asset);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('la flèche du haut revient en arrière sans choisir', (tester) async {
    _phone(tester);
    ProfileSheetResult? result = ProfileSheetResult.like;
    final cache = FakeMediaCache();
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => result =
                await showProfileSheet(context, item: _sampleItem(), cache: cache, pool: VideoPool(cache: cache)),
            child: const Text('Ouvrir la fiche'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Ouvrir la fiche'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_downward_rounded));
    await tester.pumpAndSettle();

    expect(result, isNull);
  });
}
