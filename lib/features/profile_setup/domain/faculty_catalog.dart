import 'package:flutter/painting.dart';

/// Une filière. Son [id] est la seule chose envoyée au serveur.
class Filiere {
  const Filiere({required this.id, required this.name});

  final String id;
  final String name;
}

/// Une faculté ou un institut de l'Université de Kara, avec ses filières.
///
/// Le logo n'est pas ici : il est cherché dans `assets/images/faculties/<id>.png` (ou
/// `.webp`, `.jpg`, `.svg`). Tant qu'il manque, un monogramme teinté de [tint] le remplace.
class Faculty {
  const Faculty({
    required this.id,
    required this.sigle,
    required this.name,
    required this.tint,
    required this.filieres,
  });

  final String id;
  final String sigle;
  final String name;
  final Color tint;
  final List<Filiere> filieres;
}

/// Catalogue des facultés et des filières.
///
/// À VALIDER avec la liste officielle : les facultés et instituts viennent de la
/// présentation publique de l'université, les filières des licences et masters publiés.
/// Pour modifier, change cette liste seulement : l'écran et les tests la lisent.
/// Ne renomme pas un `id` déjà envoyé au serveur.
abstract final class FacultyCatalog {
  static const List<Faculty> all = [
    Faculty(
      id: 'flesh',
      sigle: 'FLESH',
      name: 'Lettres et Sciences Humaines',
      tint: Color(0xFFB5367A),
      filieres: [
        Filiere(id: 'flesh-anglais', name: 'Anglais'),
        Filiere(id: 'flesh-histoire', name: 'Histoire'),
        Filiere(id: 'flesh-geographie', name: 'Géographie'),
        Filiere(id: 'flesh-lettres-modernes', name: 'Lettres modernes'),
        Filiere(id: 'flesh-linguistique', name: 'Linguistique'),
        Filiere(id: 'flesh-phissa', name: 'Philosophie, anthropologie et sociologie'),
        Filiere(id: 'flesh-atdr', name: 'Aménagement du territoire et développement régional'),
        Filiere(id: "flesh-LPMC", name: "communication"),
        Filiere(id: "flesh-LPTS", name: "Travail social"),
        Filiere(id: 'flesh-LPSL', name: "Science du langage"),
        Filiere(id: 'flesh-LPLEA', name: 'Langue étrangère appliquée'),
        Filiere(id: 'flesh-sociologie', name: "Sociologie")
      ],
    ),
    Faculty(
      id: 'fdsp',
      sigle: 'FDSP',
      name: 'Droit et Sciences Politiques',
      tint: Color(0xFFC2573A),
      filieres: [
        Filiere(id: 'fdsp-droit-public', name: 'Droit public'),
        Filiere(id: 'fdsp-droit-prive', name: 'Droit privé'),
        Filiere(id: 'fdsp-sciences-politiques', name: 'Sciences politiques'),
        Filiere(id: "fdsp-métier-admin-térritoriale", name: "Administration térritoriale"),
        Filiere(id: "fdsp-LPAA", name: "Assistance administrative"),
        Filiere(id: "fdsp-master-justice-droit", name: "MASTER-justice et droit du procès-contentieux judiciaire"),


      ],
    ),
    Faculty(
      id: 'faseg',
      sigle: 'FaSEG',
      name: 'Sciences Économiques et de Gestion',
      tint: Color(0xFFB8892E),
      filieres: [
        Filiere(id: 'faseg-economie', name: 'Sciences économiques'),
        Filiere(id: 'faseg-gestion', name: 'Sciences de gestion'),
        Filiere(id: 'faseg-planification', name: 'Planification du développement'),
        Filiere(id: "", name: ""),
        Filiere(id: "", name: ""),
        Filiere(id: "" ,name: "")
      ],
    ),
    Faculty(
      id: 'fast',
      sigle: 'FaST',
      name: 'Sciences et Techniques',
      tint: Color(0xFF2E8F8A),
      filieres: [
        Filiere(id: 'fast-mathematiques', name: 'Mathématiques'),
        Filiere(id: 'fast-physique', name: 'Physique'),
        Filiere(id: 'fast-chimie', name: 'Chimie'),
        Filiere(id: 'fast-multimedia', name: 'Métiers du multimédia et d’Internet'),
      ],
    ),
    Faculty(
      id: 'fss',
      sigle: 'FSS',
      name: 'Sciences de la Santé',
      tint: Color(0xFF3F8F4E),
      filieres: [
        Filiere(id: 'fss-sante', name: 'Sciences de la santé'),
      ],
    ),
    Faculty(
      id: 'isma',
      sigle: 'ISMA',
      name: 'Institut Supérieur des Métiers de l’Agriculture',
      tint: Color(0xFF7A9B2E),
      filieres: [
        Filiere(id: 'isma-agriculture', name: 'Métiers de l’agriculture'),
      ],
    ),
    Faculty(
      id: 'ispau',
      sigle: 'ISPAU',
      name: 'Institut de Formation en Sciences Pédagogiques et Administration Universitaire',
      tint: Color(0xFF5B5FC7),
      filieres: [
        Filiere(
            id: 'ispau-pedagogie', 
            name: 'Sciences pédagogiques et administration universitaire'
        ),

      ],
    ),
    Faculty(
      id: "ceproduc",
      sigle: "CEPRODUC",
      name: "Centre d'Excellence en Protection Durable Des cultures",
      tint: Color(0xFF5BC79C),
      filieres: [
        Filiere(id: "none", name: "nothing")
      ]

    )
  ];

  static Faculty? facultyById(String id) {
    for (final faculty in all) {
      if (faculty.id == id) return faculty;
    }
    return null;
  }

  static Faculty? facultyOfFiliere(String filiereId) {
    for (final faculty in all) {
      if (faculty.filieres.any((f) => f.id == filiereId)) return faculty;
    }
    return null;
  }

  static Filiere? filiereById(String filiereId) {
    for (final faculty in all) {
      for (final filiere in faculty.filieres) {
        if (filiere.id == filiereId) return filiere;
      }
    }
    return null;
  }

  const FacultyCatalog._();
}
