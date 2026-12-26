import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/theme/loveline_colors.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';
import 'package:loveline/features/swipe/presentation/widgets/discovery_screen.dart';
import 'package:loveline/features/swipe/presentation/widgets/main_navigation_bar.dart';
import 'package:loveline/features/swipe/presentation/widgets/swipe_metrics.dart';

Widget host(Widget child) => MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, extensions: const [LovelineColors.dark]),
      home: Scaffold(body: child),
    );

SwipeProfile profile({bool online = false, DateTime? lastActiveAt}) => SwipeProfile(
      id: 1,
      firstName: 'Awa',
      age: 22,
      bio: '',
      media: const [SwipeMedia(id: 1, kind: SwipeMediaKind.photo, url: '')],
      isOnline: online,
      lastActiveAt: lastActiveAt,
    );

void main() {
  testWidgets('Top Picks affiche les profils du fil et leur présence réelle', (tester) async {
    final item = FeedItem(impressionId: 1, profile: profile(online: true));
    await tester.pumpWidget(host(DiscoveryScreen(
      recommendations: [item],
      givenLikes: const [],
      canViewLikes: false,
    )));

    expect(find.text('Recently Active'), findsOneWidget);
    expect(find.text('Recommended'), findsOneWidget);
    expect(find.text('En ligne'), findsNWidgets(2));
    expect(find.text('Awa 22'), findsNWidgets(2)); // pas de virgule, comme sur la maquette
  });

  testWidgets('les likes reçus restent verrouillés quand le serveur ne donne pas le droit',
      (tester) async {
    await tester.pumpWidget(host(const DiscoveryScreen(
      recommendations: [],
      givenLikes: [],
      canViewLikes: false,
    )));

    await tester.tap(find.text('Likes reçus'));
    await tester.pumpAndSettle();

    expect(find.text('Découvre qui t’a liké'), findsOneWidget);
    expect(find.text('Cette liste est réservée aux abonnés.'), findsOneWidget);
  });

  testWidgets('la navigation expose quatre destinations, sans l\'étincelle', (tester) async {
    var selected = 0;
    await tester.pumpWidget(host(MainNavigationBar(
      selectedIndex: selected,
      onDestinationSelected: (index) => selected = index,
    )));

    for (final label in ['Swipe', 'Explorer', 'Messages', 'Profil']) {
      expect(find.byTooltip(label), findsOneWidget);
    }
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);
    expect(find.byType(SvgPicture), findsNWidgets(4));

    await tester.tap(find.byTooltip('Messages'));
    expect(selected, 2);
    await tester.tap(find.byTooltip('Profil'));
    expect(selected, 3);
  });

  testWidgets('la barre ne prend que sa hauteur dans un Scaffold, les icônes restent en bas',
      (tester) async {
    // Régression : un Center sans hauteur fixe occupait tout l'écran et collait les icônes au milieu.
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, extensions: const [LovelineColors.dark]),
      home: Scaffold(
        body: const SizedBox.expand(),
        bottomNavigationBar: MainNavigationBar(selectedIndex: 0, onDestinationSelected: (_) {}),
      ),
    ));

    final size = tester.getSize(find.byType(MainNavigationBar));
    expect(size.height, lessThanOrEqualTo(MainNavigationBar.height + 1));
    final icon = tester.getCenter(find.byTooltip('Swipe'));
    expect(icon.dy, greaterThan(800 - MainNavigationBar.height - 1)); // écran de 800 dp de haut
  });

  test('les boutons sont répartis comme sur la maquette', () {
    final centers = buttonCenters(393, five: true);
    expect(centers[2], closeTo(196.5, 0.01));
    expect(centers[3] - centers[2], closeTo(79, 0.5));
    expect(centers[4] - centers[2], closeTo(147.4, 0.5));
    expect(centers[2] - centers[0], closeTo(centers[4] - centers[2], 0.01));
  });
}
