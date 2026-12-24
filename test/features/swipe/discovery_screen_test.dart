import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/theme/loveline_colors.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';
import 'package:loveline/features/swipe/presentation/widgets/discovery_screen.dart';
import 'package:loveline/features/swipe/presentation/widgets/main_navigation_bar.dart';

Widget host(Widget child) => MaterialApp(
      theme: ThemeData(
          brightness: Brightness.dark, extensions: const [LovelineColors.dark]),
      home: Scaffold(body: child),
    );

SwipeProfile profile({bool online = false, DateTime? lastActiveAt}) =>
    SwipeProfile(
      id: 1,
      firstName: 'Awa',
      age: 22,
      bio: '',
      media: const [SwipeMedia(id: 1, kind: SwipeMediaKind.photo, url: '')],
      isOnline: online,
      lastActiveAt: lastActiveAt,
    );

void main() {
  testWidgets('Top Picks affiche les profils du fil et leur présence réelle',
      (tester) async {
    final item = FeedItem(
      impressionId: 1,
      profile: profile(online: true),
    );
    await tester.pumpWidget(host(DiscoveryScreen(
      recommendations: [item],
      givenLikes: const [],
      canViewLikes: false,
    )));

    expect(find.text('Recently Active'), findsOneWidget);
    expect(find.text('Recommended'), findsOneWidget);
    expect(find.text('En ligne'), findsNWidgets(2));
    expect(find.text('Awa, 22'), findsNWidgets(2));
  });

  testWidgets(
      'les likes reçus restent verrouillés quand le serveur ne donne pas le droit',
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

  testWidgets('la navigation expose cinq destinations et sélectionne Top Picks',
      (tester) async {
    var selected = 0;
    await tester.pumpWidget(host(MainNavigationBar(
      selectedIndex: selected,
      onDestinationSelected: (index) => selected = index,
    )));

    for (final icon in [
      Icons.local_fire_department_rounded,
      Icons.grid_view_rounded,
      Icons.auto_awesome_rounded,
      Icons.chat_bubble_rounded,
      Icons.person_rounded,
    ]) {
      expect(find.byIcon(icon), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Top Picks'));
    expect(selected, 2);
  });
}
