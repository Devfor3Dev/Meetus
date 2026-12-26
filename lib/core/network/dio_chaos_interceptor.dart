import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Intercepteur Dio pour le Chaos Engineering sur mobile.
///
/// Désynchronise les requêtes (race conditions), simule des coupures réseau aléatoires
/// et corrompt subtilement les réponses JSON pour tester la robustesse des modèles
/// de données et du State Management.
class DioChaosInterceptor extends Interceptor {
  DioChaosInterceptor({
    this.enabled = const bool.fromEnvironment('CHAOS_ENABLED'),
    this.failureRate = 0.05,
    this.delayRate = 0.15,
  });

  final bool enabled;
  final double failureRate;
  final double delayRate;
  final Random _random = Random();

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!enabled) {
      handler.next(options);
      return;
    }

    // 1. Simulation de coupure / Timeout réseau imprévisible
    if (_random.nextDouble() < failureRate) {
      debugPrint('[CHAOS] Simulation coupure réseau sur : ${options.path}');
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: '[CHAOS] Network connection forcibly severed by chaos testing',
        ),
      );
      return;
    }

    // 2. Latence aléatoire pour provoquer des Race Conditions
    if (_random.nextDouble() < delayRate) {
      final delayMs = 300 + _random.nextInt(2500);
      debugPrint('[CHAOS] Injection latence ${delayMs}ms sur : ${options.path}');
      await Future<void>.delayed(Duration(milliseconds: delayMs));
    }

    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (!enabled) {
      handler.next(response);
      return;
    }

    // 3. Inversion / Mutation légère du JSON (fuzzing de contrat)
    final data = response.data;
    if (_random.nextDouble() < 0.03 && data is Map<String, dynamic>) {
      debugPrint('[CHAOS] Injecting JSON mutation on response for ${response.requestOptions.path}');
      final keys = data.keys.toList();
      if (keys.isNotEmpty) {
        final keyToMutate = keys[_random.nextInt(keys.length)];
        data[keyToMutate] = null; // Mutation nulle inattendue
      }
    }

    handler.next(response);
  }
}
