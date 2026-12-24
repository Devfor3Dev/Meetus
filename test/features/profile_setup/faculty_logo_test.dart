import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/profile_setup/domain/faculty_catalog.dart';
import 'package:loveline/features/profile_setup/presentation/widgets/faculty_logo.dart';

void main() {
  testWidgets(
    'affiche les logos des facultés présents dans les assets',
    (tester) async {
      const logos = {
        'ceproduc': 'assets/images/faculties/ceproduc.png',
        'enp': 'assets/images/faculties/enp.png',
        'faseg': 'assets/images/faculties/faseg.png',
        'fast': 'assets/images/faculties/fast.png',
        'fdsp': 'assets/images/faculties/fdsp.png',
        'fss': 'assets/images/faculties/fss.png',
        'isma': 'assets/images/faculties/isma.png',
        'ispau': 'assets/images/faculties/ispau.png',
      };

      for (final entry in logos.entries) {
        final faculty = FacultyCatalog.facultyById(entry.key)!;
        final asset = await rootBundle.load(entry.value);
        expect(asset.lengthInBytes, greaterThan(0), reason: entry.key);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: FacultyLogo(faculty: faculty)),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName == entry.value,
          ),
          findsOneWidget,
          reason: entry.key,
        );
      }
    },
  );
}
