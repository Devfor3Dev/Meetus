import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/constants/app_assets.dart';
import 'package:loveline/core/theme/loveline_colors.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';
import 'package:loveline/features/swipe/presentation/widgets/profile_badge_icon.dart';
import 'package:loveline/features/swipe/presentation/widgets/swipe_action_bar.dart';

Widget host(Widget child) => MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, extensions: const [LovelineColors.dark]),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  test('les cinq images de boutons sont des PNG transparents', () async {
    const assets = [
      AppAssets.swipePassButton,
      AppAssets.swipeLikeButton,
      AppAssets.swipeRewindButton,
      AppAssets.swipeSuperButton,
      AppAssets.swipeBoostButton,
    ];

    for (final asset in assets) {
      final data = await rootBundle.load(asset);
      expect(data.buffer.asUint8List().take(8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final center = ((image.height ~/ 2) * image.width + image.width ~/ 2) * 4;
      expect(pixels!.getUint8(3), 0, reason: '$asset : le coin doit être transparent');
      expect(pixels.getUint8(center + 3), 255, reason: '$asset : le centre doit être plein');
      image.dispose();
      codec.dispose();
    }
  });

  group('badge', () {
    testWidgets('chaque statut a sa couleur et son libellé', (tester) async {
      final handle = tester.ensureSemantics();
      final colors = <Color>{};
      for (final kind in BadgeKind.values) {
        await tester.pumpWidget(
            host(ProfileBadgeIcon(badge: ProfileBadge(kind: kind, label: 'Libellé ${kind.name}'))));
        expect(find.bySemanticsLabel('Libellé ${kind.name}'), findsOneWidget);
        colors.add(tester.widget<Icon>(find.byIcon(Icons.verified)).color!);
      }
      expect(colors, hasLength(BadgeKind.values.length)); // la couleur ne se répète pas
      handle.dispose();
    });
  });

  group('barre d\'action', () {
    Finder action(String path) => find.byKey(ValueKey<String>('swipe-action-$path'));

    late int pass, rewind, boost, superLike, like;

    setUp(() => pass = rewind = boost = superLike = like = 0);

    Widget bar({bool enabled = true, int? left, bool boostActive = false}) => host(
          SizedBox(
            width: 360,
            child: SwipeActionBar(
              enabled: enabled,
              superLikesRemaining: left,
              boostActive: boostActive,
              onPass: () => pass++,
              onRewind: () => rewind++,
              onBoost: () => boost++,
              onSuperLike: () => superLike++,
              onLike: () => like++,
            ),
          ),
        );

    testWidgets('les cinq boutons sont branchés, chacun à sa fonction', (tester) async {
      await tester.pumpWidget(bar());
      await tester.pumpAndSettle();

      await tester.tap(action(AppAssets.swipePassButton));
      await tester.tap(action(AppAssets.swipeRewindButton));
      await tester.tap(action(AppAssets.swipeBoostButton));
      await tester.tap(action(AppAssets.swipeSuperButton));
      await tester.tap(action(AppAssets.swipeLikeButton));
      await tester.pump();

      expect([pass, rewind, boost, superLike, like], [1, 1, 1, 1, 1]);
    });

    testWidgets('l\'ordre suit la maquette : retour, passer, j\'aime, super like, boost', (tester) async {
      await tester.pumpWidget(bar());
      await tester.pumpAndSettle();
      final xs = [
        AppAssets.swipeRewindButton,
        AppAssets.swipePassButton,
        AppAssets.swipeLikeButton,
        AppAssets.swipeSuperButton,
        AppAssets.swipeBoostButton
      ].map((name) => tester.getCenter(action(name)).dx).toList();
      expect(xs, orderedEquals([...xs]..sort()));
    });

    testWidgets('seul j\'aime est gros, les quatre autres ont la même taille', (tester) async {
      await tester.pumpWidget(bar());
      await tester.pumpAndSettle();
      double sizeOf(String name) => tester.getSize(action(name)).width;

      expect(sizeOf(AppAssets.swipeLikeButton), SwipeActionBar.bigSize);
      for (final small in [
        AppAssets.swipeRewindButton,
        AppAssets.swipePassButton,
        AppAssets.swipeSuperButton,
        AppAssets.swipeBoostButton,
      ]) {
        expect(sizeOf(small), SwipeActionBar.smallSize, reason: small);
      }
      expect(SwipeActionBar.bigSize, greaterThan(SwipeActionBar.smallSize));
    });

    testWidgets('les boutons restent dans la largeur disponible', (tester) async {
      await tester.pumpWidget(bar());
      await tester.pumpAndSettle();
      final bar0 = tester.getRect(find.byType(SwipeActionBar));
      for (final name in [AppAssets.swipeRewindButton, AppAssets.swipeBoostButton]) {
        final rect = tester.getRect(action(name));
        expect(rect.left, greaterThanOrEqualTo(bar0.left));
        expect(rect.right, lessThanOrEqualTo(bar0.right));
      }
    });

    testWidgets('désactivée, elle ne répond plus', (tester) async {
      await tester.pumpWidget(bar(enabled: false));
      await tester.pumpAndSettle();
      await tester.tap(action(AppAssets.swipeLikeButton), warnIfMissed: false);
      await tester.tap(action(AppAssets.swipeSuperButton), warnIfMissed: false);
      await tester.pump();
      expect([like, superLike], [0, 0]);
    });

    testWidgets('le super like affiche ce qu\'il en reste', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(bar(left: 3));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
      expect(find.bySemanticsLabel('Super like, 3 restants aujourd’hui'), findsOneWidget);

      await tester.pumpWidget(bar(left: 1));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Super like, 1 restant aujourd’hui'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('sans quota connu, pas de compteur', (tester) async {
      await tester.pumpWidget(bar());
      await tester.pumpAndSettle();
      expect(find.text('3'), findsNothing);
    });

    testWidgets('un boost actif se lit aussi sans la couleur', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(bar(boostActive: true));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Boost actif'), findsOneWidget);
      handle.dispose();
    });
  });
}
