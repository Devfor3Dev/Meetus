/// Genre choisi. Les valeurs d'API sont celles du modèle Django (`M` et `F`).
enum Gender {
  female('F'),
  male('M');

  const Gender(this.apiValue);

  final String apiValue;

  static Gender? fromApi(String? value) {
    for (final gender in Gender.values) {
      if (gender.apiValue == value) return gender;
    }
    return null;
  }
}
