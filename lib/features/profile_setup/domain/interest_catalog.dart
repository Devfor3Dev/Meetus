/// Un centre d'intérêt. Son [id] est ce qui part au serveur, il ne change jamais.
class Interest {
  const Interest(this.id, this.label);

  final String id;
  final String label;
}

class InterestGroup {
  const InterestGroup({required this.id, required this.title, required this.interests});

  final String id;
  final String title;
  final List<Interest> interests;
}

/// Un choix entre deux camps. Les deux côtés sont des centres d'intérêt comme les autres.
class Duel {
  const Duel({required this.id, required this.a, required this.b});

  final String id;
  final Interest a;
  final Interest b;
}

/// Centres d'intérêt proposés.
///
/// Parti pris : rien de générique (lecture, voyage, danse). Ce sont des choses dont on
/// parle vraiment entre étudiants à Kara, des camps à prendre, et des manières d'être.
/// Ces listes sont faites pour être corrigées : modifie, ajoute ou retire librement, mais
/// ne change pas un `id` déjà envoyé au serveur (c'est lui que le backend stocke).
abstract final class InterestCatalog {
  static const int minSelected = 3;
  static const int maxSelected = 10;

  static const List<Duel> duels = [
    Duel(
      id: 'duel-foot',
      a: Interest('foot-barca', 'Team Barça'),
      b: Interest('foot-real', 'Team Real'),
    ),
    Duel(
      id: 'duel-plat',
      a: Interest('plat-pate', 'Team pâte'),
      b: Interest('plat-riz', 'Team riz'),
    ),
    Duel(
      id: 'duel-rythme',
      a: Interest('rythme-matin', 'Lève-tôt'),
      b: Interest('rythme-nuit', 'Oiseau de nuit'),
    ),
    Duel(
      id: 'duel-contact',
      a: Interest('contact-vocal', 'Messages vocaux'),
      b: Interest('contact-appel', 'Appels'),
    ),
    Duel(
      id: 'duel-ecran',
      a: Interest('ecran-nollywood', 'Nollywood'),
      b: Interest('ecran-kdrama', 'Séries coréennes'),
    ),
    Duel(
      id: 'duel-musique',
      a: Interest('musique-afrobeats', 'Afrobeats'),
      b: Interest('musique-amapiano', 'Amapiano'),
    ),
    Duel(
      id: 'duel-heure',
      a: Interest('heure-ponctuel', 'Toujours à l’heure'),
      b: Interest('heure-retard', 'Toujours en retard'),
    ),
  ];

  static const List<InterestGroup> groups = [
    InterestGroup(
      id: 'etre',
      title: 'Ta façon d’être',
      interests: [
        Interest('etre-artiste', 'Artiste dans l’âme'),
        Interest('etre-photographe', 'Photographe du dimanche'),
        Interest('etre-cinephile', 'Cinéphile'),
        Interest('etre-bavard', 'Bavard'),
        Interest('etre-timide', 'Timide au début'),
        Interest('etre-rire', 'Rire à pleine voix'),
        Interest('etre-debats', 'Débats interminables'),
        Interest('etre-romantique', 'Romantique en secret'),
        Interest('etre-curieux', 'Toujours une question'),
        Interest('etre-casanier', 'Casanier'),
      ],
    ),
    InterestGroup(
      id: 'musique',
      title: 'Dans tes écouteurs',
      interests: [
        Interest('musique-coupe-decale', 'Coupé-décalé'),
        Interest('musique-rap-fr', 'Rap français'),
        Interest('musique-rap-us', 'Rap US'),
        Interest('musique-rnb', 'RnB'),
        Interest('musique-gospel', 'Gospel et louange'),
        Interest('musique-reggae', 'Reggae'),
        Interest('musique-rumba', 'Rumba congolaise'),
        Interest('musique-togo', 'Musique togolaise'),
        Interest('musique-concerts', 'Concerts et festivals'),
        Interest('musique-chanter', 'Chanter sous la douche'),
      ],
    ),
    InterestGroup(
      id: 'ecran',
      title: 'Devant l’écran',
      interests: [
        Interest('ecran-anime', 'Animés'),
        Interest('ecran-turques', 'Séries turques'),
        Interest('ecran-telenovelas', 'Telenovelas'),
        Interest('ecran-action', 'Films d’action'),
        Interest('ecran-standup', 'Stand-up et humour'),
        Interest('ecran-memes', 'Mèmes'),
        Interest('ecran-youtube', 'YouTubeurs africains'),
        Interest('ecran-docs', 'Documentaires'),
      ],
    ),
    InterestGroup(
      id: 'sport',
      title: 'Sur le terrain',
      interests: [
        Interest('sport-premier-league', 'Premier League'),
        Interest('sport-ldc', 'Ligue des champions'),
        Interest('sport-quartier', 'Foot de quartier'),
        Interest('sport-efootball', 'eFootball sur téléphone'),
        Interest('sport-basket', 'Basket'),
        Interest('sport-muscu', 'Muscu'),
        Interest('sport-running', 'Course à pied'),
        Interest('sport-boxe', 'Boxe et arts martiaux'),
        Interest('sport-evala', 'Evala et lutte traditionnelle'),
      ],
    ),
    InterestGroup(
      id: 'assiette',
      title: 'Dans l’assiette',
      interests: [
        Interest('assiette-sauce-graine', 'Sauce graine'),
        Interest('assiette-gboma', 'Gboma dessi'),
        Interest('assiette-alloco', 'Alloco et poisson braisé'),
        Interest('assiette-brochettes', 'Brochettes du soir'),
        Interest('assiette-bissap', 'Jus de bissap'),
        Interest('assiette-cuisine', 'Cuisiner pour les autres'),
        Interest('assiette-patisserie', 'Pâtisserie'),
        Interest('assiette-cafe', 'Café du matin'),
      ],
    ),
    InterestGroup(
      id: 'business',
      title: 'Ton business',
      interests: [
        Interest('business-entrepreneur', 'Entrepreneuriat'),
        Interest('business-tontine', 'Tontine et épargne'),
        Interest('business-crypto', 'Crypto et trading'),
        Interest('business-freelance', 'Freelance'),
        Interest('business-whatsapp', 'Je vends sur WhatsApp'),
        Interest('business-agri', 'Agriculture et élevage'),
        Interest('business-asso', 'Associations étudiantes'),
        Interest('business-politique', 'Politique et débats citoyens'),
      ],
    ),
    InterestGroup(
      id: 'style',
      title: 'Ton style',
      interests: [
        Interest('style-friperie', 'Chasseur de friperie'),
        Interest('style-sneakers', 'Sneakers'),
        Interest('style-pagne', 'Pagne et couture sur mesure'),
        Interest('style-coiffure', 'Tresses et coiffure'),
        Interest('style-parfums', 'Parfums'),
        Interest('style-skincare', 'Soins de la peau'),
        Interest('style-afro', 'Mode afro'),
      ],
    ),
    InterestGroup(
      id: 'tech',
      title: 'Écrans et jeux',
      interests: [
        Interest('tech-gaming', 'Jeux sur mobile'),
        Interest('tech-code', 'Code et développement'),
        Interest('tech-montage', 'Montage vidéo'),
        Interest('tech-ia', 'Intelligence artificielle'),
        Interest('tech-createur', 'Créateur de contenu'),
        Interest('tech-tiktok', 'TikTok sans fin'),
      ],
    ),
    InterestGroup(
      id: 'dehors',
      title: 'Dehors',
      interests: [
        Interest('dehors-rando', 'Randonnée dans les monts Kabyè'),
        Interest('dehors-moto', 'Balade à moto'),
        Interest('dehors-soirees', 'Soirées entre amis'),
        Interest('dehors-traditions', 'Traditions et fêtes du village'),
        Interest('dehors-karaoke', 'Karaoké'),
      ],
    ),
    InterestGroup(
      id: 'valeurs',
      title: 'Ce qui compte',
      interests: [
        Interest('valeurs-chretien', 'Foi chrétienne'),
        Interest('valeurs-musulman', 'Foi musulmane'),
        Interest('valeurs-spirituel', 'Spiritualité'),
        Interest('valeurs-benevolat', 'Bénévolat et entraide'),
        Interest('valeurs-famille', 'Famille avant tout'),
      ],
    ),
  ];

  /// Tous les identifiants, duels compris.
  static Iterable<String> get allIds sync* {
    for (final duel in duels) {
      yield duel.a.id;
      yield duel.b.id;
    }
    for (final group in groups) {
      for (final interest in group.interests) {
        yield interest.id;
      }
    }
  }

  static bool isKnown(String id) => allIds.contains(id);

  const InterestCatalog._();
}
