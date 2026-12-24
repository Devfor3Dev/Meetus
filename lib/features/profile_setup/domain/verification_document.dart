/// Documents acceptés pour vérifier l'identité d'un étudiant.
enum VerificationDocType {
  studentCard('student_card', 'Carte d’étudiant'),
  registrationForm('registration_form', 'Fiche d’inscription'),
  courseSheet('course_sheet', 'Fiche d’UE'),
  other('other', 'Autre document valable');

  const VerificationDocType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static VerificationDocType? fromApi(String? value) {
    for (final type in VerificationDocType.values) {
      if (type.apiValue == value) return type;
    }
    return null;
  }
}

/// Délai laissé pour vérifier un compte quand la vérification est reportée. Le compte est
/// banni et supprimé passé ce délai : c'est le serveur qui l'applique, l'application
/// ne fait que prévenir.
const int kVerificationDeadlineDays = 7;
