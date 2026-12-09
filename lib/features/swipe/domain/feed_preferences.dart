import 'package:flutter/foundation.dart';

/// Les filtres du swipe : tranche d'âge, profils vérifiés, filières.
///
/// Le genre n'est PAS un filtre : un garçon ne voit que des filles et inversement. C'est une règle du serveur, que
/// l'application n'a ni à afficher ni à régler.
@immutable
class FeedPreferences {
  const FeedPreferences({
    this.ageMin = minAge,
    this.ageMax = maxAge,
    this.onlyVerified = false,
    this.filieres = const <String>{},
  });

  /// Bornes du curseur d'âge. Le serveur accepte jusqu'à 99, l'interface s'arrête à 60 : au-delà il
  /// n'y a pas d'étudiants, et un curseur trop long est difficile à régler au doigt.
  static const int minAge = 18;
  static const int maxAge = 60;

  final int ageMin;
  final int ageMax;
  final bool onlyVerified;
  final Set<String> filieres;

  /// Nombre de filtres actifs, affiché sur le bouton de filtres.
  int get activeCount =>
      (ageMin != minAge || ageMax != maxAge ? 1 : 0) +
      (onlyVerified ? 1 : 0) +
      (filieres.isNotEmpty ? 1 : 0);

  FeedPreferences copyWith({
    int? ageMin,
    int? ageMax,
    bool? onlyVerified,
    Set<String>? filieres,
  }) {
    return FeedPreferences(
      ageMin: ageMin ?? this.ageMin,
      ageMax: ageMax ?? this.ageMax,
      onlyVerified: onlyVerified ?? this.onlyVerified,
      filieres: filieres ?? this.filieres,
    );
  }

  static FeedPreferences fromJson(Map<String, dynamic> json) {
    final filieres = json['filieres'];
    return FeedPreferences(
      ageMin: json['age_min'] as int? ?? minAge,
      ageMax: json['age_max'] as int? ?? maxAge,
      onlyVerified: json['only_verified'] as bool? ?? false,
      filieres: filieres is List ? filieres.whereType<String>().toSet() : const <String>{},
    );
  }

  Map<String, Object?> toJson() => {
        'age_min': ageMin,
        'age_max': ageMax,
        'only_verified': onlyVerified,
        'filieres': filieres.toList()..sort(),
      };

  @override
  bool operator ==(Object other) =>
      other is FeedPreferences &&
      other.ageMin == ageMin &&
      other.ageMax == ageMax &&
      other.onlyVerified == onlyVerified &&
      setEquals(other.filieres, filieres);

  @override
  int get hashCode => Object.hash(ageMin, ageMax, onlyVerified, Object.hashAllUnordered(filieres));
}

/// Motifs de signalement, avec les valeurs d'API.
enum ReportReason {
  fake('fake', 'Faux profil'),
  inappropriate('inappropriate', 'Contenu inapproprié'),
  harassment('harassment', 'Harcèlement'),
  minor('minor', 'Il ou elle a l’air mineur(e)'),
  scam('scam', 'Arnaque'),
  other('other', 'Autre');

  const ReportReason(this.apiValue, this.label);

  final String apiValue;
  final String label;
}
