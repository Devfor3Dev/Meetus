import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/widgets/asset_lookup.dart';
import '../../domain/faculty_catalog.dart';

/// Logo d'une faculté, rond. Cherchez dans `assets/images/faculties/<id>.png|webp|jpg|svg`.
/// Tant que le fichier manque, un monogramme (le sigle sur la teinte de la faculté) va donc être
/// affiché à la place : l'écran est complet dès le premier jour, et on peut ajouter le logo sans toucher au code, tout est déjà configuré
///donc vous n'avez pas à toucher le code

///
/// Les logos sont embarqués dans l'application plutôt que d'être  servis par le backend :
/// comme ils ne changent  presque jamais, on peut les embarquer directement dans le l'app
/// ils pourront s'afficher sans réseau et sans délai, le serveur n'a juste
/// besoin que de l'identifiant de la filière.
class FacultyLogo extends StatelessWidget {
  const FacultyLogo({super.key, required this.faculty, this.size = 72});

  final Faculty faculty;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: FutureBuilder<String?>(
          future: AssetLookup.find(
            AppAssets.facultiesDir,
            faculty.id,
            const ['png', 'webp', 'jpg', 'jpeg', 'svg'],
          ),
          builder: (context, snapshot) {
            final path = snapshot.data;
            if (path == null) return _Monogram(faculty: faculty, size: size);
            return ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.all(size * 0.08),
                child: path.endsWith('.svg')
                    ? SvgPicture.asset(path, fit: BoxFit.contain)
                    : Image.asset(
                        path,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) =>
                            _Monogram(faculty: faculty, size: size),
                      ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram({required this.faculty, required this.size});

  final Faculty faculty;
  final double size;

  @override
  Widget build(BuildContext context) {
    final sigle = faculty.sigle;
    final fontSize = size * (sigle.length > 4 ? 0.2 : 0.26);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [faculty.tint, Color.alphaBlend(const Color(0x66000000), faculty.tint)],
        ),
      ),
      child: Center(
        child: ExcludeSemantics(
          child: Text(
            sigle,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
        ),
      ),
    );
  }
}
