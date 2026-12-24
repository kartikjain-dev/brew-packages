import 'package:brew_ui/brew_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// The navigation gallery, in light and dark, for each app-like seed, against
/// Flutter's accessibility guidelines, on a phone and on a desktop.
void main() {
  for (final MapEntry(key: name, value: seed) in seeds.entries) {
    for (final brightness in Brightness.values) {
      for (final size in const [Size(390, 1500), Size(1200, 1500)]) {
        testWidgets(
          'navigation meets a11y guidelines: $name ${brightness.name} '
          '${size.width.round()} px',
          (tester) async {
            final handle = tester.ensureSemantics();
            await pumpBrew(
              tester,
              const BrewNavigationGallery(),
              seed: seed,
              brightness: brightness,
              size: size,
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            handle.dispose();
          },
        );
      }
    }
  }

  testWidgets('the command palette meets a11y guidelines', (tester) async {
    for (final brightness in Brightness.values) {
      final handle = tester.ensureSemantics();
      await pumpBrew(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => BrewCommandPalette.show(
              context,
              recentIds: const ['mail'],
              commands: [
                for (final page in BrewNavigationGallery.index.pages)
                  BrewCommand(
                    id: page.id,
                    label: page.label,
                    group: 'Go to',
                    icon: page.icon ?? Icons.article_outlined,
                    detail: BrewNavigationGallery.index.contextOf(page),
                    current: page.id == 'board',
                    shortcut: page.id == 'mail' ? 'Ctrl+I' : null,
                  ),
              ],
            ),
            child: const Text('Open the palette'),
          ),
        ),
        brightness: brightness,
        size: const Size(390, 800),
      );
      await tester.tap(find.text('Open the palette'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    }
  });
}
