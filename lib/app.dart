import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'core/di/injection.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/profile_setup/data/age_sync_service.dart';

class LovelineApp extends StatefulWidget {
  const LovelineApp({super.key});

  @override
  State<LovelineApp> createState() => _LovelineAppState();
}

class _LovelineAppState extends State<LovelineApp> with WidgetsBindingObserver {
  // :  recréer le routeur à chaque build ferait perdre la navigation, donc on le crée une fois
  final GoRouter _router = buildAppRouter();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncAge();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  /// Au retour dans l'application, l'âge est recalculé à partir de la date de naissance
  /// gardée sur l'appareil, et renvoyé au serveur seulement s'il a changé.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncAge();
  }

  void _syncAge() => unawaited(getIt<AgeSyncService>().syncIfNeeded());

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Loveline',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: _router,
    );
  }
}
