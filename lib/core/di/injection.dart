import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';

import '../../features/swipe/data/demo_swipe_repository.dart';
import '../../features/swipe/data/swipe_repository.dart';
import '../constants/app_flags.dart';
import 'injection.config.dart';

final GetIt getIt = GetIt.instance;

/// Point d'entrée de l'injection de dépendances,
/// `injectable` génère `injection.config.dart` avec
/// `dart run build_runner build --delete-conflicting-outputs`.
@InjectableInit(
  initializerName: 'init',
  preferRelativeImports: true,
  asExtension: true,
)
Future<void> configureDependencies() async {
  await getIt.init();
  if (AppFlags.feedDemo) {
    // Fil de démonstration : profils fictifs, sans serveur de swipe. `--dart-define=FEED_DEMO=true`.
    // Doit passer avant la première lecture de SwipeRepository (l'EventTracker la lit à sa création).
    await getIt.unregister<SwipeRepository>();
    getIt.registerLazySingleton<SwipeRepository>(DemoSwipeRepository.new);
  }
}
