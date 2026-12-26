# Interface de swipe

Tout ce qui suit vient de mesures prises sur les maquettes (écran de 393 pt de large). Les nombres sont réunis dans
`swipe_metrics.dart` : si vous en changez un, la carte, la fiche, les boutons et l'écran Explorer suivent.

## Navigation

Quatre onglets : Swipe, Explorer, Messages, Profil. L'onglet étincelle des maquettes n'existe plus, sa liste (Recently Active,
Recommended, likes) est dans Explorer.

Fond `#090909`, 56 pt de haut plus la zone du geste système. L'onglet actif a un carré de 56 pt avec un liseré rose de 2 pt en haut
(`#FF3376`) qui s'estompe vers le bas. La flamme est dessinée à la main (`flame_icon.dart`), l'icône Material a un trou au milieu.
Si les icônes se retrouvent au milieu de l'écran, c'est qu'un `Center` ou un `Expanded` sans `SizedBox` est revenu dans
`MainNavigationBar`. Le test de `discovery_screen_test.dart` vérifie ce cas.

## La carte

- Menu : rond de 40 pt, trois points à la verticale, à 16 pt du bord. Il contient aussi « Couper le son », la maquette n'a pas de
  bouton de son.
- Segments : 2 pt de haut, 5 pt d'écart, 22 pt sous le menu. Sur une vidéo, le premier se remplit avec la lecture.
- Prénom et âge : Exo 2 Regular 40 pt, interlettrage 1,4. Point vert de 8 pt à 11 pt du texte.
- Trois pastilles de 22 pt de haut, 13 pt de texte. La bio fait 15 pt Exo 2 Light sur trois lignes au maximum.
- Flèche vers le haut : rond de 36 pt à droite du prénom. Elle ouvre la fiche, comme glisser vers le haut.
- Le bas de la bio est à 95 pt au-dessus de la barre du bas.

## Le geste

La carte garde sa place et s'incline autour du milieu de son bord bas, proportionnellement au doigt (18° au maximum). Rien ne bouge
en haut, en bas ou en profondeur, pas de teinte, pas de mot. Au relâchement, si le doigt a passé 28 % de la largeur (ou allait vite),
elle finit de basculer jusqu'à 40° en s'effaçant. Sinon elle revient droite avec un ressort. Le super like part à droite.

## Les boutons

Retour, Passer, J'aime (62 pt), Super like, Boost (52 pt). Centres à ±20,1 % et ±37,5 % de la largeur autour du milieu, le bas du
gros bouton à 9 pt au-dessus de la barre. Ce sont les PNG de `assets/icons/swipe_*.png`, découpés dans la planche. La fiche reprend
les trois du milieu aux mêmes écarts.

## La fiche

Photo plein écran. Prénom et âge en haut à gauche (Exo 2 SemiBold 25 pt), flèche vers le bas à droite (rond de 36 pt), segments 20 pt
plus bas. Le panneau de verre démarre à 59 % de la hauteur, 5 pt de marge de chaque côté, rayon 24, flou 24, bord clair.

Les photos sont alignées à l'horizontale de trois façons : on glisse, on touche le tiers gauche ou droit de l'image, ou on touche une
vignette dans la bande « Photos » du panneau (carrés arrondis de 88 pt, 10 pt d'écart, la dernière coupée par le bord). Le tiers du
milieu met une vidéo en pause.

## Explorer

Deux pastilles accolées de 32 pt (Likes reçus, Top Picks), puis Recently Active et Recommended en grille de deux colonnes. Les
cartes font 170 × 222 pt, rayon 18, 17 pt d'écart en largeur et 19 pt en hauteur. Prénom et âge sans virgule, comme sur la maquette.
« See More » déplie la liste au-delà de quatre profils.

## Les animations « pop » et les vidéos

Inchangées : `ReactionBurst` joue les cinq Lottie de `assets/lottie/` (générés par `python tool/make_lotties.py`), et le
`VideoPool` garde trois décodeurs au plus (courante, suivante, précédente).

## Icônes et animations : on ne dessine rien à la main

- Les quatre icônes de la barre du bas sont des SVG de Tabler Icons (licence MIT), dans `assets/icons/nav/`. Pour en changer, remplacez
  le fichier en gardant le nom.
- Les cinq animations « pop » (`assets/lottie/pop_*.json`) viennent de useAnimations (MIT) : cœur, croix, étoile, éclair, flèche
  circulaire. Seules les couleurs ont été changées, pour suivre celles des boutons. Pour en remplacer une, déposez un autre fichier
  Lottie sous le même nom. Si un fichier manque, `ReactionBurst` ne joue rien et rien ne plante.
