import '../../domain/swipe_models.dart';

extension ProfileHeadline on SwipeProfile {
  /// « Pinky 24 », comme sur les maquettes : pas de virgule. `title` garde sa virgule
  /// pour les listes (Top Picks, Tes likes).
  String get headline => age == null ? firstName : '$firstName $age';
}
