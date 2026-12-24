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
        Filiere(id: "fdsp-master-justice-droit", name: "Master: recherche justice et droit du procès-contentieux judiciaire"),
        Filiere(id: 'fdsp-master-science-po-gouv-po', name: 'Master: recherche en science politiques-Gouvernance internationale'),
        Filiere(id: 'fdsp-master-science-po-gouv-inter', name: 'Master: recherche en science politiques-Gouvernance politique'),



      ],
    ),
    Faculty(
      id: 'faseg',
      sigle: 'FaSEG',
      name: 'Sciences Économiques et de Gestion',
      tint: Color(0xFFB8892E),
      filieres: [
        Filiere(id: 'faseg-economie', name: 'Économie '),
        Filiere(id: 'faseg-gestion', name: 'Gestion'),
        Filiere(id: 'faseg-planification', name: 'Planification, Suivi-Evaluation des programmes et Projets de Développement Local'),
        Filiere(id: "faseg-admin-entreprise", name: "Administration des Entreprises"),
        Filiere(id: "faseg-master-plan-dev", name: "Master: Planification du développement"),
        Filiere(id: "faseg-master-admin-entreprise", name: "Master: Administration des entreprise"),
      ],
    ),
    Faculty(
      id: 'fast',
      sigle: 'FaST',
      name: 'Sciences et Techniques',
      tint: Color(0xFF2E8F8A),
      filieres: [
        Filiere(id: 'fast-mathematiques', name: 'Mathématiques'),
        Filiere(id: 'fast-ens-mathematiques', name: 'Enseignement de Mathématiques'),
        Filiere(id: 'fast-physique', name: 'Sciences Physiques'),
        Filiere(id: 'fast-ens-physique', name: 'Enseignement de Sciences Physiques'),
        Filiere(id: 'fast-chimie', name: 'Chimie'),
        Filiere(id: "fast-ctrl-qualité", name: "Contrôle Qualité et Sécurité Sanitaire des Aliments"),
        Filiere(id: "fast-statistique", name: "Statistique"),
        Filiere(id: "fast-svt", name: 'Science de la Vie et de la Terre'),
        Filiere(id: "fast-ens-svt", name: "Enseignement en Science de la Vie et de la terre et Physique-chimie"),
        Filiere(id: 'fast-multimedia', name: 'Métiers du multimédia et d’Internet'),
        Filiere(id: "fast-lcap", name: 'Chimie, Agroalimentaires et Pharmacologiques'),
        Filiere(id: "fast-chimie-eau-env", name: 'Chimie, Eau, Assainissement'),
        Filiere(id: "fast-master-eau", name: "Master: Gestion de l'eau et de l'environnement"),
      ],
    ),
    Faculty(
      id: 'fss',
      sigle: 'FSS',
      name: 'Sciences de la Santé',
      tint: Color(0xFF3F8F4E),
      filieres: [
        Filiere(id: 'fss-sante', name: 'Sciences de la santé'),
        Filiere(id: 'fss-medecine', name: 'Médecine'),
        Filiere(id: 'fss-pharmacie', name: 'Pharmacie'),
      ],
    ),
    Faculty(
      id: 'enp',
      sigle: 'ENP',
      name: 'École Nationale Polytechnique',
      tint: Color(0xFF1B4965),
      filieres: [
        Filiere(id: 'enp-genie-civil', name: 'Génie Civil'),
        Filiere(id: 'enp-genie-electrique', name: 'Génie Électrique'),
        Filiere(id: 'enp-genie-mecanique', name: 'Génie Mécanique'),
        Filiere(id: 'enp-genie-logiciel', name: 'Génie Logiciel'),
        Filiere(id: 'enp-cyber', name: 'Sécurité informatique et Cybersécurité'),
        Filiere(id: 'enp-maintenance', name: 'S'),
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
          name: 'Sciences pédagogiques et administration universitaire',
        ),
      ],
    ),
    Faculty(
      id: 'ceproduc',
      sigle: 'CEPRODUC',
      name: 'Centre d’Excellence en Protection Durable des Cultures',
      tint: Color(0xFF5BC79C),
      filieres: [
        Filiere(id: 'ceproduc-protection', name: 'Protection durable des cultures'),
      ],
    ),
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
